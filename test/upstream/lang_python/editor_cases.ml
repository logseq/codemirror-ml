(* Supplemental Python editor cases checked against @codemirror/lang-python
   6.2.1 and @lezer/python 1.1.20. *)

open Codemirror_ml_autocomplete
open Codemirror_ml_language
open Codemirror_ml_lang_python
open Codemirror_ml_state
open Lezer_common
module H = Codemirror_ml_lezer_highlight.Highlight

let check condition message = if not condition then failwith message
let string text = Utf16.of_code_units text |> Utf16.to_utf8

let state doc =
  Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         [
           Language.Support.extension (python ());
           Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    ()

let change state ~from ?to_ insert =
  let changes =
    Change_set.Edit { from; to_; insert = Some (Change_set.String (Utf16.of_utf8 insert)) }
  in
  Editor_state.update state [ Transaction.spec ~changes () ] |> Transaction.state

let editor_tree_and_metadata () =
  let state = state "# 🐍\ndef f(name):\n  return f\"hi {name}\"\nx =" in
  check (Language.syntax_tree_available state) "Expected a complete Python tree";
  let tree = Language.syntax_tree state in
  let tree_string = Tree.to_string tree in
  check
    (tree_string =
     {|Script(Comment,FunctionDefinition(def,VariableName,ParamList("(",VariableName,")"),Body(":",ReturnStatement(return,FormatString(FormatReplacement("{",VariableName,"}"))))),AssignStatement(VariableName,AssignOp,⚠))|})
    tree_string;
  let spans tree =
    let spans = ref [] in
    Tree.iterate
      ~enter:(fun cursor ->
        spans := (Tree_cursor.name cursor, Tree_cursor.from cursor, Tree_cursor.to_ cursor) :: !spans;
        true)
      tree;
    List.rev !spans
  in
  let prefix =
    [
      ("Comment", 0, 4); ("FunctionDefinition", 5, 40); ("def", 5, 8);
      ("VariableName", 9, 10); ("ParamList", 10, 16); ("(", 10, 11);
      ("VariableName", 11, 15); (")", 15, 16); ("Body", 16, 40);
      (":", 16, 17); ("ReturnStatement", 20, 39); ("return", 20, 26);
      ("FormatString", 27, 39); ("FormatReplacement", 32, 38);
      ("{", 32, 33); ("VariableName", 33, 37); ("}", 37, 38);
    ]
  in
  check
    (spans tree =
     ("Script", 0, 43) :: prefix
     @ [ ("AssignStatement", 40, 43); ("VariableName", 40, 41); ("AssignOp", 42, 43); ("⚠", 43, 43) ])
    "UTF-16 spans in the incomplete document";
  let edited = change state ~from:43 " [1, 2]" in
  check (Language.syntax_tree_available edited) "Expected a complete tree after editing";
  let edited_tree = Language.syntax_tree edited in
  let tree_string = Tree.to_string edited_tree in
  check
    (tree_string =
     {|Script(Comment,FunctionDefinition(def,VariableName,ParamList("(",VariableName,")"),Body(":",ReturnStatement(return,FormatString(FormatReplacement("{",VariableName,"}"))))),AssignStatement(VariableName,AssignOp,ArrayExpression("[",Number,",",Number,"]")))|})
    tree_string;
  check
    (spans edited_tree =
     ("Script", 0, 50) :: prefix
     @ [ ("AssignStatement", 40, 50); ("VariableName", 40, 41); ("AssignOp", 42, 43);
         ("ArrayExpression", 44, 50); ("[", 44, 45); ("Number", 45, 46); (",", 46, 47);
         ("Number", 48, 49); ("]", 49, 50) ])
    "UTF-16 spans after repairing the incomplete assignment";
  let theme =
    let open H.Tags in
    H.Highlighter.of_tags
      [
        ([ comment ], "comment"); ([ definition_keyword ], "definition-keyword");
        ([ control_keyword ], "control-keyword"); ([ keyword ], "keyword");
        ([ variable_name ], "variable"); ([ definition variable_name ], "definition");
        ([ function_ variable_name ], "function"); ([ string ], "string");
        ([ brace ], "brace"); ([ number ], "number");
      ]
  in
  let highlighted = ref [] in
  H.highlight_tree
    ~put_style:(fun from to_ style -> highlighted := (from, to_, style) :: !highlighted)
    edited_tree [ theme ];
  check
    (List.rev !highlighted =
     [ (0, 4, "comment"); (5, 8, "definition-keyword"); (9, 10, "definition");
       (11, 15, "variable"); (20, 26, "control-keyword"); (27, 32, "string");
       (32, 33, "brace"); (33, 37, "variable"); (37, 38, "brace");
       (38, 39, "string"); (40, 41, "variable"); (45, 46, "number"); (48, 49, "number") ])
    "Pinned Python highlight spans";
  check
    (Fold.foldable state ~line_start:5 ~line_end:17 = Some { Fold.from = 17; to_ = 39 })
    "Python body fold";
  check
    (match Editor_state.language_data_at state Language.Data.comment_tokens 5 with
     | [ { line = Some line; block = None } ] -> Utf16.to_utf8 line = "#"
     | _ -> false)
    "Python line-comment metadata";
  check
    (match Editor_state.language_data_at state Language.Data.close_brackets 5 with
     | [ { brackets = Some brackets; before = None; string_prefixes = Some string_prefixes } ] ->
         List.map Utf16.to_utf8 brackets = [ "("; "["; "{"; "'"; "\""; "'''"; "\"\"\"" ]
         && List.map Utf16.to_utf8 string_prefixes = [ "f"; "fr"; "rf"; "r"; "u"; "b"; "br"; "rb"; "F"; "FR"; "RF"; "R"; "U"; "B"; "BR"; "RB" ]
     | _ -> false)
    "Python close-bracket and string-prefix metadata";
  match Editor_state.language_data_at state Indent.indent_on_input_rule 5 with
  | [ trigger ] ->
      let check_trigger expected text =
        check (trigger (Utf16.of_utf8 text) = expected) ("Indent trigger for " ^ text)
      in
      List.iter (check_trigger true) [ "  }"; "  elif "; "  case _:"; "  case " ];
      List.iter (check_trigger false) [ "  if "; "  else"; "  case x:y"; "  case x::" ]
  | _ -> failwith "Expected the Python indent-on-input predicate"

let complete source state ~pos ~activation =
  let context =
    {
      Completion.state;
      pos;
      activation;
      view = None;
      aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ());
    }
  in
  match Completion.run_source source context with
  | Completion.Immediate result -> result
  | Completion.Async _ -> failwith "Expected a synchronous Python completion"

let local_scopes () =
  let editor =
    state
      "import os as system\nfrom pkg import orig as imported\nouter = 1\nclass Hidden:\n  private = 2\ndef fun(arg, default=fallback, *rest, **kwargs):\n  café = arg\n  for item in items:\n    match item:\n      case captured:\n        local = café\n        ca"
  in
  let query state =
    let pos = Text.length (Editor_state.doc state) in
    let sources = Editor.sources_at state ~pos in
    match sources with
    | [ local; _global ] -> (
        match complete local state ~pos ~activation:Implicit with
        | Some result -> result
        | None -> failwith "Expected local completions")
    | _ -> failwith "Expected two ordered completion sources through language data"
  in
  let expected =
    [
      ("local", "variable"); ("captured", "variable"); ("item", "variable");
      ("café", "variable"); ("arg", "variable"); ("default", "variable");
      ("system", "namespace"); ("imported", "variable"); ("outer", "variable");
      ("Hidden", "class"); ("fun", "function");
    ]
  in
  let names (result : (_, _, _, _) Completion.source_result) =
    List.map
      (fun option ->
        (string option.Completion.label, Option.fold ~none:"" ~some:string option.kind))
      result.options
  in
  let result = query editor in
  check (result.from = 240 && result.to_ = None) "Local query replacement range";
  check (names result = expected) "Ordered visible definitions with upstream kinds";
  (match result.valid_for with
  | Some valid ->
      let valid text = valid text ~from:240 ~to_:242 editor in
      check (valid [| 0x63; 0x61; 0x66; 0xe9 |]) "Unicode identifier";
      check (valid [| 0xd83d; 0xdc0d |]) "UTF-16 identifier matching";
      check (not (valid [||] || valid [| 0x61; 0xa0 |])) "Invalid identifier"
  | None -> failwith "Expected local completion validity predicate");
  let edited = change editor ~from:13 ~to_:19 "platform" in
  let edited_result = query edited in
  check (edited_result.from = 242) "Mapped query after a top-level edit";
  check
    (names edited_result =
     List.map (function "system", kind -> ("platform", kind) | entry -> entry) expected)
    "Updated scope results after a neighboring edit";
  let local_completion_source = Editor.bind local_completion_source in
  let global_completion = Editor.bind global_completion in
  let suppressed =
    [
      ("foo.bar", 7); ("\"text\"", 5); ("# text", 6); ("f\"text\"", 6);
    ]
  in
  List.iter
    (fun (doc, pos) ->
      let state = state doc in
      check (complete local_completion_source state ~pos ~activation:Explicit = None) doc;
      check (complete global_completion state ~pos ~activation:Explicit = None) doc)
    suppressed;
  let formatted = state "f\"{inner}\"" in
  check
    (match complete local_completion_source formatted ~pos:8 ~activation:Explicit with
     | Some { from = 3; options = []; _ } -> true
     | _ -> false)
    "Local completion inside a format replacement";
  check
    (complete global_completion formatted ~pos:8 ~activation:Explicit = None)
    "Global completion respects the containing format string"

let supplemental_editor_cases =
  [
    ("Python editor tree, highlighting and metadata", editor_tree_and_metadata);
    ("Python local completion scopes and exclusions", local_scopes);
  ]

let () =
  List.iter
    (fun (title, run) ->
      try run () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    supplemental_editor_cases;
  Printf.printf "Python editor: %d supplemental cases passed\n"
    (List.length supplemental_editor_cases)
