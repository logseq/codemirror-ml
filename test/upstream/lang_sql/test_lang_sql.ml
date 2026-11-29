open Codemirror_ml_lang_sql
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Completion = Codemirror_ml_autocomplete.Completion
module Editor = Codemirror_ml_autocomplete.Editor
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let doc = "select \"💡\".x, ('💡'\n  )\nfrom t;\n/* a\n b */"

let initial =
  {|Script(Statement(Keyword,CompositeIdentifier(QuotedIdentifier,".",Identifier),Punctuation,Parens("(",String,")"),Keyword,Identifier,";"),BlockComment)|}

let starts =
  [
    ("Keyword", 0, 6);
    ("CompositeIdentifier", 7, 13);
    ("QuotedIdentifier", 7, 11);
    (".", 11, 12);
    ("Identifier", 12, 13);
    ("Punctuation", 13, 14);
  ]

let initial_spans =
  [ ("Script", 0, 43); ("Statement", 0, 32) ]
  @ starts
  @ [
      ("Parens", 15, 24);
      ("(", 15, 16);
      ("String", 16, 20);
      (")", 23, 24);
      ("Keyword", 25, 29);
      ("Identifier", 30, 31);
      (";", 31, 32);
      ("BlockComment", 33, 43);
    ]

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

let recovery () =
  let state = create_state (sql ()) in
  Token_cases.check_tree initial initial_spans (Language.syntax_tree state);
  let changes = Change_set.Edit { from = 23; to_ = Some 24; insert = None } in
  let updated =
    Transaction.state
      (Editor_state.update state [ Transaction.spec ~changes () ])
  in
  let expected =
    {|Script(Statement(Keyword,CompositeIdentifier(QuotedIdentifier,".",Identifier),Punctuation,Parens("(",String,Keyword,Identifier,⚠),";"),BlockComment)|}
  in
  let spans =
    [ ("Script", 0, 42); ("Statement", 0, 31) ]
    @ starts
    @ [
        ("Parens", 15, 30);
        ("(", 15, 16);
        ("String", 16, 20);
        ("Keyword", 24, 28);
        ("Identifier", 29, 30);
        ("⚠", 30, 30);
        (";", 30, 31);
        ("BlockComment", 32, 42);
      ]
  in
  Token_cases.check_tree expected spans (Language.syntax_tree updated)

let editor_properties () =
  let support = sql () in
  let state = create_state support in
  let standard = Language.Lr_language.language (language standard_sql) in
  assert (Language.Support.language support == standard);
  assert (Language.is_active_at standard state 7);
  let language_data key = Editor_state.language_data_at state key 0 in
  let open Language.Data in
  let utf16 = Utf16.of_utf8 in
  assert (
    language_data comment_tokens
    = [
        {
          line = Some (utf16 "--");
          block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
        };
      ]);
  assert (
    language_data close_brackets
    = [
        {
          brackets = [ "("; "["; "{"; "'"; "\""; "`" ];
          before = None;
          string_prefixes = [];
        };
      ]);
  assert (Indent.get_indentation_at state 25 = Some 2);
  assert (
    Fold.foldable state ~line_start:0 ~line_end:20
    = Some { Range.from = 20; to_ = 32 });
  assert (
    Fold.foldable state ~line_start:33 ~line_end:37
    = Some { Range.from = 35; to_ = 41 });
  let open Highlight in
  let highlighter =
    Highlighter.of_tags
      [
        ([ Tags.keyword ], "keyword");
        ([ Tags.special Tags.string ], "quoted");
        ([ Tags.name ], "name");
        ([ Tags.punctuation ], "punctuation");
        ([ Tags.string ], "string");
        ([ Tags.paren ], "paren");
        ([ Tags.block_comment ], "comment");
      ]
  in
  let spans = ref [] in
  highlight_tree (Language.syntax_tree state) [ highlighter ]
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans);
  assert (
    List.rev !spans
    = [
        (0, 6, "keyword");
        (7, 11, "quoted");
        (12, 13, "name");
        (13, 14, "punctuation");
        (15, 16, "paren");
        (16, 20, "string");
        (23, 24, "paren");
        (25, 29, "keyword");
        (30, 31, "name");
        (33, 43, "comment");
      ])

let completion_integration () =
  let dialect =
    define
      { (spec postgresql) with keywords = Some "select from ß 𐐨"; types = "" }
    |> configure_language ~name:"application-sql"
  in
  let config =
    {
      default_config with
      schema = Some (Namespaces [ ("app.users", Columns [ Column "id" ]) ]);
      default_schema = Some "app";
      upper_case_keywords = true;
    }
  in
  let state = create_state ~doc:"select u" (sql ~dialect ~config ()) in
  let pos = 8 in
  assert (
    Language.name (Language.Lr_language.language (language dialect))
    = "application-sql");
  assert (
    Language.is_active_at
      (Language.Lr_language.language (language dialect))
      state pos);
  let context =
    {
      Completion.state;
      pos;
      activation = Implicit;
      view = None;
      aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ());
    }
  in
  let host =
    { Editor.apply_snippet = (fun _ () _ ~from:_ ~to_:_ -> assert false) }
  in
  let label option =
    Utf16.of_code_units option.Completion.label |> Utf16.to_utf8
  in
  let query source =
    match source.Editor.run host context with
    | Completion.Immediate (Some result) ->
        (result.from, List.map label result.options)
    | _ -> failwith "Expected a synchronous SQL completion result"
  in
  match Editor.sources_at state ~pos with
  | [ schema_source; keyword_source ] ->
      assert (query schema_source = (7, [ "app"; "users" ]));
      assert (
        query keyword_source
        = ( 7,
            [ "FALSE"; "TRUE"; "UNKNOWN"; "NULL"; "SELECT"; "FROM"; "SS"; "𐐀" ]
          ))
  | _ -> failwith "Expected schema then keyword sources on the selected dialect"

let run name case =
  try case () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let supplemental_cases =
  [
    ("Edited SQL recovery and UTF-16 spans", recovery);
    ( "SQL language data, indentation, folding, and highlighting",
      editor_properties );
    ("Production SQL language and completion extension", completion_integration);
  ]

let () =
  List.iter (fun (name, case) -> run name case) Token_cases.token_cases;
  List.iter
    (fun (name, case) -> run name case)
    Completion_cases.completion_cases;
  List.iter (fun (name, case) -> run name case) supplemental_cases;
  Printf.printf
    "SQL: %d upstream tokenizer cases, %d upstream completion cases, %d \
     supplemental checks passed\n"
    (List.length Token_cases.token_cases)
    (List.length Completion_cases.completion_cases)
    (List.length supplemental_cases)
