(* Supplemental references for @lezer/json a48f95d0 and
   @codemirror/lang-json ef0c630e. Lint expectations come from the upstream
   jsonParseLinter on Node v24.21.0 (V8 13.6.233.17-node.53). *)

open Codemirror_ml_lang_json
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Lint = Codemirror_ml_lint.Lint

let check ?(show = fun _ -> "<value>") expected actual =
  if expected <> actual then
    failwith
      (Printf.sprintf "expected %s, got %s" (show expected) (show actual))

let bytes text = Input.Text.of_wtf8 text

let state ?extensions text =
  Editor_state.create ?extensions ~doc:(Change_set.String (bytes text)) ()

let editor_doc = "{\n  \"k🔑\": [\n    true, false, null, 42, \"s🌕\"\n  ]\n}"

let configured_state () =
  state
    ~extensions:
      (Extension.group
         [
           Language.Support.extension (json ());
           Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    editor_doc

let check_raw_parser () =
  let tree =
    Lezer_lr.Parse.parse Lezer_json.parser
      (Input.of_text (bytes {|{"😀":[0,false],"x":null}|}))
  in
  check ~show:Fun.id
    {|JsonText(Object("{",Property(PropertyName,":",Array("[",Number,",",False,"]")),",",Property(PropertyName,":",Null),"}"))|}
    (Tree.to_string tree);
  let nodes = ref [] in
  Tree_cursor.iterate
    ~enter:(fun cursor ->
      let node_name = Tree_cursor.name cursor in
      (match node_name with
      | "{" | "}" | "[" | "]" | "," | ":" -> ()
      | _ ->
          nodes :=
            (node_name, Tree_cursor.from cursor, Tree_cursor.to_ cursor)
            :: !nodes);
      true)
    (Tree.cursor tree);
  check
    [
      ("JsonText", 0, 25);
      ("Object", 0, 25);
      ("Property", 1, 15);
      ("PropertyName", 1, 5);
      ("Array", 6, 15);
      ("Number", 7, 8);
      ("False", 9, 14);
      ("Property", 16, 24);
      ("PropertyName", 16, 19);
      ("Null", 20, 24);
    ]
    (List.rev !nodes)

let check_language_data () =
  let editor = configured_state () in
  let language = Language.Lr_language.language json_language in
  check ~show:Fun.id "json" (Language.name language);
  check true (Language.Support.language (json ()) == language);
  check
    [
      {
        Language.Data.brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "["; "{"; "\"" ]);
        before = None;
        string_prefixes = None;
      };
    ]
    (Editor_state.language_data_at editor Language.Data.close_brackets 0);
  match Editor_state.language_data_at editor Indent.indent_on_input_rule 0 with
  | [ trigger ] ->
      List.iter
        (fun (text, expected) ->
          check ~show:string_of_bool expected (trigger (bytes text)))
        [
          ("\u{a0}}", true);
          ("\u{85}]", false);
          ("] ", false);
          ("]\n", false);
          ("\u{2028}]", true);
        ]
  | _ -> failwith "expected the JSON indentation trigger"

let check_indent_and_fold () =
  let editor = configured_state () in
  let document = Editor_state.doc editor in
  let lines =
    List.init (Text.lines document) (fun index ->
        Text.line_bounds document (index + 1))
  in
  check
    (List.map Option.some [ 0; 2; 4; 2; 0 ])
    (List.map
       (fun (line : Text.line_bounds) ->
         Indent.get_indentation_at editor line.from)
       lines);
  check
    [
      Some { Range.from = 1; to_ = 50 };
      Some { Range.from = 12; to_ = 48 };
      None;
      None;
      None;
    ]
    (List.map
       (fun (line : Text.line_bounds) ->
         Fold.foldable editor ~line_start:line.from ~line_end:line.to_)
       lines)

let check_highlighting () =
  let editor = configured_state () in
  let open Highlight.Tags in
  let highlighter =
    Highlight.Highlighter.of_tags
      [
        ([ string ], "string");
        ([ number ], "number");
        ([ bool ], "bool");
        ([ property_name ], "propertyName");
        ([ null ], "null");
        ([ separator ], "separator");
        ([ square_bracket ], "squareBracket");
        ([ brace ], "brace");
      ]
  in
  let spans = ref [] in
  Highlight.highlight_tree (Language.syntax_tree editor) [ highlighter ]
    ~put_style:(fun from to_ tag -> spans := (from, to_, tag) :: !spans);
  check
    [
      (0, 1, "brace");
      (4, 9, "propertyName");
      (9, 10, "separator");
      (11, 12, "squareBracket");
      (17, 21, "bool");
      (21, 22, "separator");
      (23, 28, "bool");
      (28, 29, "separator");
      (30, 34, "null");
      (34, 35, "separator");
      (36, 38, "number");
      (38, 39, "separator");
      (40, 45, "string");
      (48, 49, "squareBracket");
      (50, 51, "brace");
    ]
    (List.rev !spans)

let lint_editor expected editor =
  match (expected, json_parse_linter () editor) with
  | None, [] -> ()
  | Some (offset, message), [ diagnostic ] ->
      check ~show:string_of_int offset diagnostic.Lint.original.from;
      check ~show:string_of_int offset diagnostic.original.to_;
      check Lint.Error diagnostic.severity;
      check ~show:String.escaped message diagnostic.message
  | None, diagnostics ->
      failwith
        (Printf.sprintf "expected valid JSON, got %d diagnostics"
           (List.length diagnostics))
  | Some _, diagnostics ->
      failwith
        (Printf.sprintf "expected one diagnostic, got %d"
           (List.length diagnostics))

let lint_error document offset message () =
  lint_editor (Some (offset, message)) (state document)

let lint_preserved_crlf () =
  let doc = Text.of_lines [ bytes "{\"x\":\"😀\"\r\n \"y\":1}" ] in
  lint_editor
    (Some
       ( 12,
         "Expected ',' or '}' after property value in JSON at position 12 \
          (line 2 column 2)" ))
    (Editor_state.create ~doc:(Change_set.Text doc) ())

let lint_deep_document () =
  let depth = 60000 in
  lint_editor None
    (state (String.make depth '[' ^ "null" ^ String.make depth ']'))

let lint_missing_quoted_line () =
  match json_parse_linter () (state "? at line 9 column 2") with
  | _ -> failwith "expected the document line lookup to fail"
  | exception Invalid_argument message ->
      check ~show:Fun.id "Invalid line number 9 in 1-line document" message

let cases =
  [
    ("Reference parser: nested JSON tree and UTF-16 spans", check_raw_parser);
    ("API: language support and ECMAScript indent-on-input", check_language_data);
    ("API: editor state indentation and folding", check_indent_and_fold);
    ("API: production Lezer highlight spans", check_highlighting);
    ( "Lint oracle: valid escapes, non-BMP, and exponent overflow",
      fun () -> lint_editor None (state {|["\uD800", "😀",-0,1e400]|}) );
    ("Lint oracle: deeply nested document", lint_deep_document);
    ( "Lint oracle: empty document",
      lint_error "" 0 "Unexpected end of JSON input" );
    ( "Lint oracle: incomplete object",
      lint_error "{" 1
        "Expected property name or '}' in JSON at position 1 (line 1 column 2)"
    );
    ( "Lint oracle: trailing object comma",
      lint_error {|{ "foo": 1, }|} 12
        "Expected double-quoted property name in JSON at position 12 (line 1 \
         column 13)" );
    ( "Lint oracle: missing object colon",
      lint_error {|{"x" 1}|} 5
        "Expected ':' after property name in JSON at position 5 (line 1 column \
         6)" );
    ( "Lint oracle: missing object comma after a surrogate pair",
      lint_error {|{"emoji":"😀" "x":1}|} 14
        "Expected ',' or '}' after property value in JSON at position 14 (line \
         1 column 15)" );
    ( "Lint oracle: missing array comma",
      lint_error "[1 2]" 3
        "Expected ',' or ']' after array element in JSON at position 3 (line 1 \
         column 4)" );
    ( "Lint oracle: trailing array comma",
      lint_error {|["a","b",]|} 0
        {|Unexpected token ']', "["a","b",]" is not valid JSON|} );
    ( "Lint oracle: unterminated string",
      lint_error {|["x|} 3
        "Unterminated string in JSON at position 3 (line 1 column 4)" );
    ( "Lint oracle: unterminated escape",
      lint_error {|"\|} 0 "Unexpected end of JSON input" );
    ( "Lint oracle: bad Unicode escape",
      lint_error {|"\u12g4"|} 5
        "Bad Unicode escape in JSON at position 5 (line 1 column 6)" );
    ( "Lint oracle: bad single-character escape",
      lint_error {|"\q"|} 2
        "Bad escaped character in JSON at position 2 (line 1 column 3)" );
    ( "Lint oracle: raw control character",
      lint_error "\"\001\"" 1
        "Bad control character in string literal in JSON at position 1 (line 1 \
         column 2)" );
    ( "Lint oracle: leading zero",
      lint_error "01" 1
        "Unexpected number in JSON at position 1 (line 1 column 2)" );
    ( "Lint oracle: missing digit after minus",
      lint_error "-" 1
        "No number after minus sign in JSON at position 1 (line 1 column 2)" );
    ( "Lint oracle: incomplete fraction",
      lint_error "1." 2
        "Unterminated fractional number in JSON at position 2 (line 1 column 3)"
    );
    ( "Lint oracle: incomplete exponent",
      lint_error "1e+" 3
        "Exponent part is missing a number in JSON at position 3 (line 1 \
         column 4)" );
    ( "Lint oracle: trailing token",
      lint_error "null false" 5
        "Unexpected non-whitespace character after JSON at position 5 (line 1 \
         column 6)" );
    ( "Lint oracle: quote in literal",
      lint_error "tru\"" 3
        "Unexpected string in JSON at position 3 (line 1 column 4)" );
    ( "Lint oracle: special invalid input",
      lint_error "undefined" 0 {|"undefined" is not valid JSON|} );
    ( "Lint oracle: unexpected non-BMP token includes its high surrogate",
      lint_error "😀" 0
        "Unexpected token '\xed\xa0\xbd', \"😀\" is not valid JSON" );
    ( "Lint oracle: context starts at document start",
      lint_error "x something longer than 20" 0
        {|Unexpected token 'x', "x somethin"... is not valid JSON|} );
    ( "Lint oracle: context surrounds unexpected token",
      lint_error "                     x y z               " 0
        {|Unexpected token 'x', ..."          x y z     "... is not valid JSON|}
    );
    ( "Lint oracle: context ends at document end",
      lint_error "                  x end" 0
        {|Unexpected token 'x', ..."          x end" is not valid JSON|} );
    ( "Lint oracle: position and clamping from quoted source",
      lint_error "? at position 99" 16
        {|Unexpected token '?', "? at position 99" is not valid JSON|} );
    ( "Lint oracle: line and column from quoted source",
      lint_error "? at line 1 column 5" 4
        {|Unexpected token '?', "? at line 1 column 5" is not valid JSON|} );
    ( "Lint oracle: quoted column zero preserves the reported point",
      lint_error "? at line 1 column 0" (-1)
        {|Unexpected token '?', "? at line 1 column 0" is not valid JSON|} );
    ("Lint oracle: nonexistent quoted line", lint_missing_quoted_line);
    ("Lint oracle: CRLF kept within a physical line", lint_preserved_crlf);
  ]

let () =
  List.iter
    (fun (name, run) ->
      try run ()
      with error ->
        failwith (Printf.sprintf "%s: %s" name (Printexc.to_string error)))
    cases
