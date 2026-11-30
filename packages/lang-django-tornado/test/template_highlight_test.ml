open Lezer_common
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Provider = Codemirror_ml_lang_django_tornado

let highlighter =
  let open Highlight.Tags in
  Highlight.Highlighter.of_tags
    [
      ([ tag_name ], "html");
      ([ attribute_name ], "attribute");
      ([ keyword ], "keyword");
      ([ variable_name ], "variable");
      ([ property_name ], "property");
      ([ special variable_name ], "filter");
      ([ string ], "string");
      ([ number ], "number");
      ([ block_comment ], "comment");
    ]

let check ?unhighlighted name support source expected =
  let input = Input.of_text (Input.Text.of_utf8 source) in
  let parser = Language.parser (Language.Support.language support) in
  let tree = Parser.parse parser input in
  let spans = ref [] in
  Highlight.highlight_tree tree [ highlighter ]
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans);
  let show (from, to_, style) = Printf.sprintf "%d:%d %s" from to_ style in
  List.iter
    (fun span ->
      if not (List.mem span !spans) then
        failwith
          (Printf.sprintf "%s: missing %s in [%s]\n%s" name (show span)
             (String.concat ", " (List.map show (List.rev !spans)))
             (Tree.to_string tree)))
    expected;
  Option.iter
    (fun (from, to_) ->
      if List.exists (fun (start, stop, _) -> start < to_ && stop > from) !spans
      then failwith (Printf.sprintf "%s: unexpected highlight at %d:%d" name from to_))
    unhighlighted

let () =
  check "django" (Provider.django ())
    "😀 <a href=\"{{ user.profile.0|default:\"x\" }}\">x</a>{% comment \"note\" %}<i>{{ ignored }}</i>\n{% endcomment %}{% load static %}<p>{{ static }}</p>"
    [
      (4, 5, "html");
      (6, 10, "attribute");
      (15, 19, "variable");
      (20, 27, "property");
      (28, 29, "property");
      (30, 37, "filter");
      (38, 41, "string");
      (51, 108, "comment");
      (111, 115, "keyword");
      (126, 127, "html");
      (131, 137, "variable");
    ];
  check ~unhighlighted:(139, 153) "tornado" (Provider.tornado ())
    "😀 <main>{% if ready %}{% module Widget(user.name) %}{{ escape({\"x\": 2}) }}{# skip {{ ignored }} #}{% comment %}still HTML<b>x</b>{% end %}{{! literal }}</main>"
    [
      (4, 8, "html");
      (12, 14, "keyword");
      (15, 20, "variable");
      (26, 32, "keyword");
      (33, 39, "variable");
      (45, 49, "property");
      (56, 62, "keyword");
      (64, 67, "string");
      (69, 70, "number");
      (75, 99, "comment");
      (123, 124, "html");
      (133, 136, "keyword");
    ]
