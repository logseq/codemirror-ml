open Codemirror_ml_language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Input = Lezer_common.Input
module Parser = Lezer_common.Parser

let () =
  let input = Input.Text.of_utf8 "x <- \"😀\"\n# note\nif (TRUE) { print(42L) }\n" in
  let language = Language.Support.language (Codemirror_ml_lang_r.r ()) in
  let tree = Parser.parse (Language.parser language) (Input.of_text input) in
  let open Highlight.Tags in
  let highlighter =
    Highlight.Highlighter.of_tags
      [
        ([ definition_operator ], "assign");
        ([ string ], "string");
        ([ line_comment ], "comment");
        ([ control_keyword ], "control");
        ([ bool ], "bool");
        ([ function_ variable_name ], "call");
        ([ number ], "number");
      ]
  in
  let spans = ref [] in
  Highlight.highlight_tree
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans)
    tree [ highlighter ];
  let expected =
    [
      (2, 4, "assign");
      (5, 9, "string");
      (10, 16, "comment");
      (17, 19, "control");
      (21, 25, "bool");
      (29, 34, "call");
      (35, 38, "number");
    ]
  in
  if List.rev !spans <> expected then (
    List.iter
      (fun (from, to_, style) -> Printf.eprintf "%d:%d %s\n" from to_ style)
      (List.rev !spans);
    failwith "Unexpected R UTF-16 highlight spans")
