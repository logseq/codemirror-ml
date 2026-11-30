module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Language = Codemirror_ml_language.Language
open Lezer_common

let () =
  let text = Input.Text.of_utf8 "# 🐚\nif true; then\n  echo \"$HOME \\$HOME\"\nfi\n" in
  let parser = Codemirror_ml_lang_bash.bash () |> Language.Support.language |> Language.parser in
  let tree = Parser.parse parser (Input.of_text text) in
  let highlighter =
    Highlight.Highlighter.of_tags
      [
        ([ Highlight.Tags.comment ], "comment");
        ([ Highlight.Tags.control_keyword ], "keyword");
        ([ Highlight.Tags.function_ Highlight.Tags.variable_name ], "command");
        ([ Highlight.Tags.string ], "string");
        ([ Highlight.Tags.variable_name ], "variable");
      ]
  in
  let spans = ref [] in
  Highlight.highlight_tree tree [ highlighter ]
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans);
  let expected =
    [
      (0, 4, "comment");
      (5, 7, "keyword");
      (8, 12, "command");
      (14, 18, "keyword");
      (21, 25, "command");
      (26, 27, "string");
      (27, 32, "variable");
      (32, 40, "string");
      (41, 43, "keyword");
    ]
  in
  let actual = List.rev !spans in
  if actual <> expected then
    failwith
      (Tree.to_string tree ^ "\n" ^ String.concat ", "
         (List.map (fun (from, to_, style) -> Printf.sprintf "%d-%d %s" from to_ style) actual))
