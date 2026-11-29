(* Supplemental reference and API tests checked against @codemirror/lang-rust
   6.0.2 and @lezer/rust 1.0.3. The CodeMirror package has no upstream cases. *)

open Codemirror_ml_lang_rust
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let check condition message = if not condition then failwith message

let check_string expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "Expected %s, got %s" expected actual)

let create ?selection ?(extensions = []) source =
  Editor_state.create ?selection
    ~doc:(Change_set.String (Utf16.of_utf8 source))
    ~extensions:
      (Extension.group
         (Language.Support.extension (rust ())
         :: Facet.of_ Language.parse_clock (fun () -> 0.)
         :: extensions))
    ()

let complete_tree state =
  check (Language.syntax_tree_available state) "Incomplete Rust syntax tree";
  Language.syntax_tree state

let spans tree =
  let buffer = Buffer.create 256 in
  let cursor = Tree.cursor tree in
  let rec collect () =
    if Buffer.length buffer > 0 then Buffer.add_char buffer ' ';
    Printf.bprintf buffer "%d:%d" (Tree_cursor.from cursor)
      (Tree_cursor.to_ cursor);
    if Tree_cursor.next cursor then collect ()
  in
  collect ();
  Buffer.contents buffer

let tree_and_highlighting () =
  let state =
    create {|use crate::thing;
fn run() { /* 🚀 */ let x = br##"a"#b"##; demo!(x); obj.act(3.0f32); }|}
  in
  let tree = complete_tree state in
  check_string
    {|SourceFile(UseDeclaration(use,ScopedIdentifier(crate,"::",BoundIdentifier),";"),FunctionItem(fn,BoundIdentifier,ParamList("(",")"),Block("{",BlockComment,LetDeclaration(let,BoundIdentifier,"=",RawString,";"),MacroInvocation(Identifier,"!",ParenthesizedTokens("(",Identifier,")"),";"),ExpressionStatement(CallExpression(FieldExpression(Identifier,FieldIdentifier),ArgList("(",Float,")")),";"),"}")))|}
    (Tree.to_string tree);
  check_string
    "0:88 0:17 0:3 4:16 4:9 9:11 11:16 16:17 18:88 18:20 21:24 24:26 24:25 \
     25:26 27:88 27:28 29:37 38:59 38:41 42:43 44:45 46:58 58:59 60:69 60:64 \
     64:65 65:68 65:66 66:67 67:68 68:69 70:86 70:85 70:77 70:73 74:77 77:85 \
     77:78 78:84 84:85 85:86 87:88"
    (spans tree);
  let highlighter =
    let open Highlight.Tags in
    Highlight.Highlighter.of_tags
      [
        ([ module_keyword ], "module");
        ([ keyword ], "keyword");
        ([ definition_keyword ], "def-keyword");
        ([ function_ (definition variable_name) ], "function-def");
        ([ definition variable_name ], "definition");
        ([ variable_name ], "variable");
        ([ special string ], "raw");
        ([ string ], "string");
        ([ block_comment ], "comment");
        ([ macro_name ], "macro");
        ([ function_ property_name ], "method");
        ([ float ], "float");
        ([ separator ], "separator");
      ]
  in
  let actual = ref [] in
  Highlight.highlight_tree tree [ highlighter ]
    ~put_style:(fun from to_ style -> actual := (from, to_, style) :: !actual);
  let render spans =
    spans
    |> List.map (fun (from, to_, style) -> Printf.sprintf "%d:%d %s" from to_ style)
    |> String.concat ", "
  in
  check_string
    (render
       [
         (0, 3, "module");
         (4, 9, "module");
         (9, 11, "separator");
         (11, 16, "definition");
         (16, 17, "separator");
         (18, 20, "def-keyword");
         (21, 24, "function-def");
         (29, 37, "comment");
         (38, 41, "def-keyword");
         (42, 43, "definition");
         (46, 58, "raw");
         (58, 59, "separator");
         (60, 64, "macro");
         (64, 65, "macro");
         (66, 67, "variable");
         (68, 69, "separator");
         (70, 73, "variable");
         (74, 77, "method");
         (78, 84, "float");
         (85, 86, "separator");
       ])
    (render (List.rev !actual))

let data () =
  let state = create "fn main() {}" in
  let language = Language.Lr_language.language rust_language in
  check_string "rust" (Language.name language);
  check (Language.is_active_at language state 6) "Inactive Rust language";
  let utf16 = Utf16.of_utf8 in
  check
    (Editor_state.language_data_at state Language.Data.comment_tokens 6
    = [
        {
          line = Some (utf16 "//");
          block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
        };
      ])
    "Unexpected comment tokens";
  check
    (Editor_state.language_data_at state Language.Data.close_brackets 6
    = [
        {
          brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]);
          before = None;
          string_prefixes = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "b"; "r"; "br" ]);
        };
      ])
    "Unexpected close bracket data";
  match Editor_state.language_data_at state Indent.indent_on_input_rule 6 with
  | [ trigger ] ->
      List.iter
        (fun (text, expected) ->
          check (trigger (utf16 text) = expected) ("Unexpected indent trigger for " ^ text))
        [
          ("\u{feff}\u{3000}{", true);
          ("\t}", true);
          ("{ ", false);
          ("}\n", false);
          ("\u{0085}}", false);
          ("else", false);
        ]
  | _ -> failwith "Expected one Rust indent trigger"

let insert ?selection ?user_event state from source =
  let changes =
    Change_set.Edit
      { from; to_ = None; insert = Some (Change_set.String (Utf16.of_utf8 source)) }
  in
  Editor_state.update state
    [ Transaction.spec ~changes ?selection ?user_event () ]
  |> Transaction.state

let indentation () =
  List.iter
    (fun (source, columns) ->
      let state = create source in
      let doc = Editor_state.doc state in
      check (Text.lines doc = List.length columns) "Unexpected indentation fixture length";
      List.iteri
        (fun index expected ->
          let line = Text.line_bounds doc (index + 1) in
          let actual = Indent.get_indentation_at state line.from in
          check (actual = expected) (Printf.sprintf "Indent on line %d in %s" (index + 1) source))
        columns)
    [
      ( {|fn run() {
  if check
  {
call();
  }
else
  {
other();
  }
  match choice {
    Choice::A =>
read(),
    _ => (),
  }
  /* 🚀
inside
  */
  let s = "one
two";
}|},
        [ Some 0; Some 2; Some 2; Some 4; Some 2; Some 2; Some 2; Some 4;
          Some 2; Some 2; Some 4; Some 6; Some 4; Some 2; Some 2; None;
          None; Some 2; None; Some 0 ] );
      ( "#[derive(\nClone\n)]\nstruct Data {\nname: String,\n}",
        List.map Option.some [ 0; 2; 0; 0; 2; 0 ] );
    ];
  let source = "fn f() {\n\u{3000}  " in
  let from = Utf16.length (Utf16.of_utf8 source) in
  let state =
    create ~selection:(Editor_selection.single from)
      ~extensions:[ Indent.indent_on_input () ] source
  in
  let state =
    insert ~selection:(Editor_selection.single (from + 1))
      ~user_event:"input.type" state from "}"
  in
  check_string "fn f() {\n}" (Utf16.to_utf8 (Editor_state.slice_doc state ()));
  check (Selection_range.head (Editor_selection.main (Editor_state.selection state)) = 10)
    "Selection did not follow Rust reindentation"

let folding () =
  let state =
    create {|fn run() {
  /* 🚀
 nested /* inner */ end
  */
  demo!{
    a, b
  };
  send(
    1,2,
  );
}|}
  in
  let doc = Editor_state.doc state in
  let folds =
    List.init (Text.lines doc) (fun index ->
        let line = Text.line_bounds doc (index + 1) in
        Fold.foldable state ~line_start:line.from ~line_end:line.to_
        |> Option.map (fun { Fold.from; to_ } -> (index + 1, from, to_)))
    |> List.filter_map Fun.id
  in
  check
    (folds = [ (1, 10, 93); (2, 15, 45); (5, 56, 68); (8, 78, 90) ])
    "Unexpected Rust folding ranges"

let edited_recovery () =
  let state = create {|fn show() { let x = r#"🚀"; }|} in
  let broken = complete_tree state in
  check_string
    {|SourceFile(FunctionItem(fn,BoundIdentifier,ParamList("(",")"),Block("{",LetDeclaration(let,BoundIdentifier,"=",Identifier,⚠),ExpressionStatement(Attribute(⚠),String,";"),"}")))|}
    (Tree.to_string broken);
  check_string
    "0:29 0:29 0:2 3:7 7:9 7:8 8:9 10:29 10:11 12:21 12:15 16:17 18:19 \
     20:21 21:21 21:27 21:22 22:22 22:26 26:27 28:29"
    (spans broken);
  let repaired = complete_tree (insert state 26 "#") in
  check_string
    {|SourceFile(FunctionItem(fn,BoundIdentifier,ParamList("(",")"),Block("{",LetDeclaration(let,BoundIdentifier,"=",RawString,";"),"}")))|}
    (Tree.to_string repaired);
  check_string
    "0:30 0:30 0:2 3:7 7:9 7:8 8:9 10:30 10:11 12:28 12:15 16:17 18:19 \
     20:27 27:28 29:30"
    (spans repaired)

let incremental_reuse () =
  let parser = Lezer_rust.parser in
  let input text chunks =
    let length = Input.Text.length text in
    Input.create ~length ~line_chunks:false ~read:(Input.Text.slice text)
      ~chunk:(fun ~from ->
        incr chunks;
        Input.Text.slice text ~from ~to_:(min length (from + 512)))
  in
  let body =
    String.concat "" (List.init 60 (fun _ -> {|  let value = br#"🚀"#; value;
|}))
  in
  let make prefix =
    String.concat ""
      (List.init 20 (fun i -> Printf.sprintf "fn %s%d() {\n%s}\n" prefix i body))
  in
  let left = make "head" and right = make "tail" in
  let left_end = Input.Text.length (Input.Text.of_utf8 left) in
  let insertion = "// insert 🚀\n" in
  let previous = Input.Text.of_utf8 (left ^ right) in
  let edited = Input.Text.of_utf8 (left ^ insertion ^ right) in
  let original = Lezer_lr.Parse.parse parser (input previous (ref 0)) in
  let change : Fragment.changed_range =
    {
      from_a = left_end;
      to_a = left_end;
      from_b = left_end;
      to_b = left_end + Input.Text.length (Input.Text.of_utf8 insertion);
    }
  in
  let fragments = Fragment.apply_changes (Fragment.add_tree original) [ change ] in
  let reused_chunks = ref 0 and fresh_chunks = ref 0 in
  let incremental = Lezer_lr.Parse.parse ~fragments parser (input edited reused_chunks) in
  let fresh = Lezer_lr.Parse.parse parser (input edited fresh_chunks) in
  check_string (Tree.to_string fresh) (Tree.to_string incremental);
  check_string (spans fresh) (spans incremental);
  let functions tree =
    Syntax_node.get_children (Tree.top_node tree) (Node_type.Name "FunctionItem")
  in
  let original_functions = functions original in
  let incremental_functions = functions incremental in
  check (List.length original_functions = 40) "Expected 40 Rust functions";
  let retained =
    List.fold_left2
      (fun count old_node new_node ->
        match (Syntax_node.tree old_node, Syntax_node.tree new_node) with
        | Some old_tree, Some new_tree when old_tree == new_tree -> count + 1
        | _ -> count)
      0 original_functions incremental_functions
  in
  check (retained >= 36) "Rust incremental parse retained fewer than 36 functions";
  check (!reused_chunks * 4 < !fresh_chunks) "Rust incremental parse rescanned too many chunks";
  Printf.printf "Rust edit: %d UTF-16 units, %d/40 function trees retained, %d/%d chunks read\n%!"
    (Input.Text.length edited) retained !reused_chunks !fresh_chunks

let rust_editor_cases =
  [
    ("Rust reference tree and highlighting at UTF-16 offsets", tree_and_highlighting);
    ("Rust language identity, comments, bracket and indent metadata", data);
    ("Rust syntax indentation and on-input transaction", indentation);
    ("Rust block, nested comment, token and argument-list folds", folding);
    ("Rust edited raw-string recovery and UTF-16 offsets", edited_recovery);
    ("Rust incremental reparse retains function trees and avoids text reads", incremental_reuse);
  ]

let () =
  List.iter
    (fun (title, test) ->
      try test () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    rust_editor_cases;
  Printf.printf "%d supplemental @codemirror/lang-rust reference and API cases passed\n%!"
    (List.length rust_editor_cases)
