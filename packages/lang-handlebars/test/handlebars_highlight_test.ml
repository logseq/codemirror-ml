module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
open Lezer_common

let () =
  let text =
    Input.Text.of_utf8
      "😀 <p>{{#if ready}}{{> card user}}{{{raw}}}{{!-- hidden\nnext --}}{{/if}}</p>"
  in
  let support = Codemirror_ml_lang_handlebars.handlebars () in
  let parser = Language.parser (Language.Support.language support) in
  let tree = Parser.parse parser (Input.of_text text) in
  let highlighter =
    let open Highlight.Tags in
    Highlight.Highlighter.of_tags
      [
        ([ tag_name ], "tag");
        ([ keyword ], "keyword");
        ([ variable_name ], "variable");
        ([ annotation ], "raw");
        ([ comment ], "comment");
      ]
  in
  let spans = ref [] in
  Highlight.highlight_tree tree [ highlighter ]
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans);
  let show (from, to_, style) = Printf.sprintf "%d:%d %s" from to_ style in
  List.iter
    (fun expected ->
      if not (List.mem expected !spans) then
        failwith
          (Printf.sprintf "Missing %s in [%s]" (show expected)
             (String.concat ", " (List.map show (List.rev !spans)))))
    [
      (4, 5, "tag");
      (8, 11, "keyword");
      (12, 17, "variable");
      (21, 22, "keyword");
      (23, 27, "variable");
      (28, 32, "variable");
      (34, 43, "raw");
      (43, 65, "comment");
      (67, 70, "keyword");
      (74, 75, "tag");
    ]
