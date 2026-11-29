(* Supplemental cases referenced against @codemirror/lang-wast 6.0.2
   (3739cffcc59c4c0a443ef78329a2b281fe71ab7c), using the pinned Lezer
   generator 1.8.1 and CodeMirror language 6.13.1. *)

open Codemirror_ml_lang_wast
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

module Lezer_highlight = Codemirror_ml_lezer_highlight.Highlight

let doc =
  {|(module
  ;; line comment
  (func $main (param i32)
    (f64.const -0x1.fp2)
    (data "💡"))
  (; block
     note ;)
)|}

let initial_tree =
  {|Module(App("(",Keyword,LineComment,App("(",Keyword,Identifier,App("(",Keyword,Type,")"),App("(",Keyword,Number,")"),App("(",Keyword,String,")"),")"),BlockComment,")"))|}

let check_tree ~length expected tree =
  let actual = Tree.to_string tree in
  if actual <> expected then
    failwith (Printf.sprintf "expected tree %s\nactual tree %s" expected actual);
  assert (Tree.length tree = length)

let reference_parse () =
  let parser = Language.Lr_language.parser wast_language in
  let tree =
    Lezer_lr.Parse.parse parser (Input.of_text (Input.Text.of_utf8 doc))
  in
  check_tree ~length:119 initial_tree tree

let create_state ?(doc = doc) support =
  Editor_state.create
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         [
           Language.Support.extension support;
           Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    ()

let reference_recovery () =
  let state = create_state (wast ()) in
  let eof = Text.length (Editor_state.doc state) in
  let changes =
    Change_set.Specs
      [
        Edit
          {
            from = 47;
            to_ = Some 50;
            insert = Some (String (Utf16.of_utf8 "i32x"));
          };
        Edit
          { from = eof; to_ = None; insert = Some (String (Utf16.of_utf8 ")")) };
      ]
  in
  let updated =
    Editor_state.update state [ Transaction.spec ~changes () ]
    |> Transaction.state
  in
  check_tree ~length:121
    {|Module(App("(",Keyword,LineComment,App("(",Keyword,Identifier,App("(",Keyword,Keyword,")"),App("(",Keyword,Number,")"),App("(",Keyword,String,")"),")"),BlockComment,")"),⚠(")"))|}
    (Language.syntax_tree updated)

let check_highlights tree =
  let open Lezer_highlight in
  let highlighter =
    Highlighter.of_tags
      [
        ([ Tags.paren ], "paren");
        ([ Tags.keyword ], "keyword");
        ([ Tags.line_comment ], "line");
        ([ Tags.variable_name ], "identifier");
        ([ Tags.type_name ], "type");
        ([ Tags.number ], "number");
        ([ Tags.string ], "string");
        ([ Tags.block_comment ], "block");
      ]
  in
  let spans = ref [] in
  highlight_tree tree [ highlighter ] ~put_style:(fun from to_ style ->
      spans := (from, to_, style) :: !spans);
  assert (
    List.rev !spans
    = [
        (0, 1, "paren");
        (1, 7, "keyword");
        (10, 25, "line");
        (28, 29, "paren");
        (29, 33, "keyword");
        (34, 39, "identifier");
        (40, 41, "paren");
        (41, 46, "keyword");
        (47, 50, "type");
        (50, 51, "paren");
        (56, 57, "paren");
        (57, 66, "keyword");
        (67, 75, "number");
        (75, 76, "paren");
        (81, 82, "paren");
        (82, 86, "keyword");
        (87, 91, "string");
        (91, 92, "paren");
        (92, 93, "paren");
        (96, 117, "block");
        (118, 119, "paren");
      ])

let api_smoke () =
  let support = wast () in
  let state = create_state support in
  let language = Language.Lr_language.language wast_language in
  assert (Language.Support.language support == language);
  assert (Language.name language = "wast");
  assert (Language.is_active_at language state 0);
  let language_data key = Editor_state.language_data_at state key 0 in
  let open Language.Data in
  let utf16 = Utf16.of_utf8 in
  assert (
    language_data comment_tokens
    = [
        { line = Some (utf16 ";;"); block = Some { opening = utf16 "(;"; closing = utf16 ";)" } };
      ]);
  assert (
    language_data close_brackets
    = [ { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "\"" ]); before = None; string_prefixes = None } ]);
  assert (language_data Indent.indent_on_input_rule = []);
  let line n = Text.line_bounds (Editor_state.doc state) n in
  let indentation n = Indent.get_indentation_at state (line n).from in
  assert (List.map indentation [ 2; 3; 4; 8 ] = [ Some 2; Some 2; Some 4; Some 0 ]);
  let fold n =
    let bounds = line n in
    Fold.foldable state ~line_start:bounds.from ~line_end:bounds.to_
  in
  assert (fold 1 = Some { Range.from = 1; to_ = 118 });
  assert (fold 6 = Some { Range.from = 98; to_ = 115 });
  check_highlights (Language.syntax_tree state)

let comment_command () =
  let state = create_state ~doc:"(module)" (wast ()) in
  let dispatch tr =
    let doc = Editor_state.doc (Transaction.state tr) in
    assert (Utf16.to_utf8 (Text.to_string doc) = ";; (module)")
  in
  assert (Codemirror_ml_commands.Comment.toggle_line_comment ~state ~dispatch)

let cases =
  [
    ("Reference parser: WAST forms and UTF-16 length", reference_parse);
    ("Reference parser: WAST specialization and recovery after an edit", reference_recovery);
    ("API smoke: WAST language support, metadata, indentation, folding and highlights", api_smoke);
    ("API integration: WAST comment command uses language metadata", comment_command);
  ]

let () =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    cases
