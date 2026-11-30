module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
open Lezer_common

let highlight support input =
  let open Highlight.Tags in
  let highlighter =
    Highlight.Highlighter.of_tags
      [
        ([ tag_name ], "html");
        ([ keyword ], "keyword");
        ([ bool ], "bool");
        ([ variable_name ], "variable");
        ([ block_comment ], "comment");
      ]
  in
  let tree = Parser.parse (Language.parser (Language.Support.language support)) input in
  let spans = ref [] in
  Highlight.highlight_tree tree [ highlighter ]
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans);
  List.rev !spans

let show spans =
  String.concat ", "
    (List.map (fun (from, to_, tag) -> Printf.sprintf "%d:%d %s" from to_ tag) spans)

let () =
  let input =
    Input.of_text
      (Input.Text.of_utf8 "😀 <p>{% if true %}{{ name }}{# note #}{% endif %}</p>")
  in
  let base = Codemirror_ml_lang_html.html () in
  let actual = highlight (Codemirror_ml_lang_twig.twig ~base ()) input in
  let expected =
    [
      (4, 5, "html");
      (9, 11, "keyword");
      (12, 16, "bool");
      (22, 26, "variable");
      (29, 39, "comment");
      (42, 47, "keyword");
      (52, 53, "html");
    ]
  in
  if expected <> actual then
    failwith (Printf.sprintf "Expected [%s], got [%s]" (show expected) (show actual))
