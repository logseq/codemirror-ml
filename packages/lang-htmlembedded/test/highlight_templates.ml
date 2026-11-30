open Codemirror_ml_language
open Codemirror_ml_lang_htmlembedded
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let highlighter =
  let open Highlight in
  Highlighter.of_tags
    [
      ([ Tags.tag_name ], "tag");
      ([ Tags.comment ], "comment");
      ([ Tags.keyword ], "keyword");
      ([ Tags.type_name ], "type");
      ([ Tags.string ], "string");
    ]

let check (dialect, body, expected_tag, keyword) =
  let comment = "<%-- 💡 %> <i>hidden</i> --%>" in
  let input =
    "<p title=\"😀<%" ^ body ^ "%>\">" ^ comment ^ "</p>"
    |> Input.Text.of_utf8
  in
  let parser =
    htmlembedded dialect |> Language.Support.language |> Language.parser
  in
  let tree = Parser.parse parser (Input.of_text input) in
  let spans = ref [] in
  let put_style from to_ style =
    let text = Input.Text.slice input ~from ~to_ |> Input.Text.to_wtf8 in
    spans := (style, text) :: !spans
  in
  Highlight.highlight_tree ~put_style tree [ highlighter ];
  let styled style text = List.mem (style, text) !spans in
  let tags =
    List.filter_map
      (fun (tag, text) -> if tag = "tag" then Some text else None)
      !spans
  in
  if
    tags <> [ "p"; "p" ]
    || not (styled "comment" comment)
    || not (styled expected_tag keyword)
    || not (styled "string" "\"🌍\"")
  then failwith ("Unexpected HTML or scriptlet highlighting for " ^ keyword)

let () =
  List.iter check
    [
      (Ejs, " const name = \"🌍\"; ", "keyword", "const");
      (Jsp, " synchronized (lock) { print(\"🌍\"); } ", "keyword", "synchronized");
      (Erb, " unless empty?\n  puts \"🌍\"\nend ", "keyword", "unless");
      (Aspx, " string name = \"🌍\"; ", "type", "string");
    ]
