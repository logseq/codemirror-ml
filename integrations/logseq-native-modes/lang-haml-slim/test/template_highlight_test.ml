open Lezer_common
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Provider = Codemirror_ml_lang_haml_slim

let highlighter =
  let open Highlight.Tags in
  Highlight.Highlighter.of_tags
    [
      ([ tag_name ], "tag");
      ([ attribute_name ], "attribute");
      ([ property_name ], "property");
      ([ variable_name ], "variable");
      ([ keyword ], "keyword");
      ([ string ], "string");
      ([ number ], "number");
      ([ comment ], "comment");
    ]

let check ?(unhighlighted = []) name support source expected =
  let input = Input.of_text (Input.Text.of_utf8 source) in
  let tree =
    Parser.parse (Language.parser (Language.Support.language support)) input
  in
  let spans = ref [] in
  Highlight.highlight_tree tree [ highlighter ]
    ~put_style:(fun from to_ style -> spans := (from, to_, style) :: !spans);
  let show (from, to_, style) = Printf.sprintf "%d:%d %s" from to_ style in
  List.iter
    (fun span ->
      if not (List.mem span !spans) then
        failwith
          (Printf.sprintf "%s: missing %s in [%s]" name (show span)
             (String.concat ", " (List.map show (List.rev !spans)))))
    expected;
  List.iter
    (fun (from, to_) ->
      if List.exists (fun (start, stop, _) -> start < to_ && stop > from) !spans
      then
        failwith
          (Printf.sprintf "%s: unexpected highlight at %d:%d" name from to_))
    unhighlighted

let () =
  check "haml" (Provider.haml ())
    "😀\n\
     %a#home(title=user.name)= link_to(\"home\")\n\
     -# hidden\n\
    \  %b= raise \"ignored\"\n\
     %p <em>outside</em>\n\
     %a{\n\
    \  title: user.label,\n\
     }= user.url\n\
     %p #{ \"#{user.label}\" } <i>tail</i>\n"
    [
      (3, 5, "tag");
      (5, 10, "attribute");
      (11, 16, "attribute");
      (22, 26, "property");
      (37, 43, "string");
      (57, 76, "comment");
      (77, 79, "tag");
      (81, 83, "tag");
      (115, 120, "property");
      (130, 133, "property");
      (148, 153, "property");
      (159, 160, "tag");
    ];
  check
    ~unhighlighted:[ (26, 49); (190, 217) ]
    "slim" (Provider.slim ())
    "😀\n\
     | Hello #{user.name}\n\
    \  strong let this be text\n\
     ruby:\n\
    \  values = [\n\
    \    42,\n\
    \  ]\n\
     p.foo(title=values.first)= values.join(\",\")\n\
     ul: li item\n\
     / hidden\n\
    \  p= ignore\n\
     p <em>done</em>\n\
     p inline body\n\
    \  strong literal after inline\n\
     span done\n"
    [
      (13, 17, "variable");
      (18, 22, "property");
      (50, 55, "keyword");
      (58, 64, "variable");
      (73, 75, "number");
      (81, 82, "tag");
      (82, 86, "attribute");
      (87, 92, "attribute");
      (100, 105, "property");
      (115, 119, "property");
      (125, 127, "tag");
      (129, 131, "tag");
      (148, 157, "comment");
      (161, 163, "tag");
      (218, 222, "tag");
    ];
  List.iter
    (fun (name, support, source, expected, unhighlighted) ->
      check ~unhighlighted name support source expected)
    [
      ( "multiline HAML attributes", Provider.haml (),
        "😀\n%a(title=\"Guide\"\n  href=url\n  aria-label=\"café 😀\"\n)= user.url\n\
         %p(title=\"Note\"\n  id=note\n) (literal text\n%em end\n",
        [ (6, 11, "attribute"); (12, 19, "string"); (22, 26, "attribute");
          (33, 43, "attribute"); (44, 53, "string"); (62, 65, "property");
          (108, 111, "tag") ],
        [ (95, 107) ] );
      ( "multiline Slim attributes", Provider.slim (),
        "😀\na[\n  title=user.name\n\n  *attrs[:link]\n  aria-label=\"café 😀\"\n]= user.url\n\
         p[\n  id=note\n] [literal text\nem end\n",
        [ (8, 13, "attribute"); (19, 23, "property"); (28, 33, "variable");
          (43, 53, "attribute"); (54, 63, "string"); (72, 75, "property");
          (105, 107, "tag") ],
        [ (92, 104) ] );
    ];
  check "Slim JavaScript and CSS filters" (Provider.slim ())
    ("javascript:\r\n  const icon = \"😀\";\r\n\r\n  const count = 42;\r\n"
     ^ "css:\r\n  .icon { color: red; }\r\np <em>done</em>\r\n")
    [ (15, 20, "keyword"); (28, 32, "string"); (53, 55, "number");
      (74, 79, "property"); (89, 90, "tag"); (92, 94, "tag") ]
