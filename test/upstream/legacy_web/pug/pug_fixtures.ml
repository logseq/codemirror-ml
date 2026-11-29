(* Generated from the pinned CodeMirror oracle by generate_fixtures.mjs. *)
let text = Codemirror_ml_legacy_modes.Mode.text

let units values =
  match Codemirror_ml_legacy_modes.Mode.Text.of_code_units values with
  | Ok slice -> slice
  | Error _ -> invalid_arg "fixture code units"

let documents =
  [
    ( "tags and literals",
      [
        (text "doctype html", [ (0, 12, Some "meta") ]);
        (text "doctypeX", [ (0, 8, Some "meta") ]);
        (text "doctype", [ (0, 7, Some "meta") ]);
        (text "html", [ (0, 4, Some "tag") ]);
        ( text "\009body#app.main[data]",
          [
            (0, 1, Some "indent");
            (1, 5, Some "tag");
            (5, 9, Some "builtin");
            (9, 14, Some "className");
            (14, 15, None);
            (15, 19, Some "tag");
            (19, 20, None);
          ] );
        ( text "  custom-element: svg:foreignObject/",
          [
            (0, 2, Some "indent");
            (2, 16, Some "tag");
            (16, 18, Some "colon");
            (18, 36, Some "tag");
          ] );
        ( text "figure: img/",
          [ (0, 6, Some "tag"); (6, 8, Some "colon"); (8, 12, Some "tag") ] );
        ( text "tag--: ",
          [
            (0, 3, Some "tag");
            (3, 4, Some "punctuation");
            (4, 5, Some "operator");
            (5, 6, None);
            (6, 7, None);
          ] );
        ( text "p Hello #{notInterpolated}",
          [ (0, 1, Some "tag"); (1, 26, Some "string") ] );
        ( text "p | Still text #{x}",
          [ (0, 1, Some "tag"); (1, 19, Some "string") ] );
        (text "| line #{x}", [ (0, 11, Some "string") ]);
        (text "|", [ (0, 1, None) ]);
        (text "  .", [ (0, 2, Some "indent"); (2, 3, Some "dot") ]);
        (text "    hello", [ (0, 4, Some "indent"); (4, 9, Some "tag") ]);
        ( text "  <em>raw</em>",
          [ (0, 2, Some "indent"); (2, 14, Some "string") ] );
        ( text "    .still-pug",
          [ (0, 4, Some "indent"); (4, 14, Some "className") ] );
        (text "a-b:", [ (0, 3, Some "tag"); (3, 4, Some "colon") ]);
        ( text "p#\240\159\152\128",
          [ (0, 1, Some "tag"); (1, 2, None); (2, 3, None); (3, 4, None) ] );
        ( units [| 112; 35; 55296 |],
          [ (0, 1, Some "tag"); (1, 2, None); (2, 3, None) ] );
        (units [| 124; 32; 55296; 32; 55357; 56832 |], [ (0, 6, Some "string") ]);
        ( text "p\194\160x",
          [ (0, 1, Some "tag"); (1, 2, None); (2, 3, Some "tag") ] );
        (text "DOCTYPE html", [ (0, 7, Some "tag"); (7, 12, Some "string") ]);
        (text "p ! foo", [ (0, 1, Some "tag"); (1, 7, Some "string") ]);
        (text ": markdown", [ (0, 2, Some "colon"); (2, 10, Some "tag") ]);
        (text ".class-1", [ (0, 8, Some "className") ]);
        (text "#_id-2", [ (0, 6, Some "builtin") ]);
      ] );
    ( "directives and indentation",
      [
        (text "yield", [ (0, 5, Some "keyword") ]);
        (text "yielding", [ (0, 8, Some "tag") ]);
        ( text "extends ./layout",
          [ (0, 7, Some "keyword"); (7, 16, Some "string") ] );
        (text "extend base", [ (0, 6, Some "keyword"); (6, 11, Some "string") ]);
        ( text "block prepend scripts",
          [ (0, 13, Some "keyword"); (13, 21, Some "variable") ] );
        ( text "block append scripts",
          [ (0, 12, Some "keyword"); (12, 20, Some "variable") ] );
        ( text "block  content",
          [ (0, 7, Some "keyword"); (7, 14, Some "variable") ] );
        (text "block", [ (0, 5, Some "keyword") ]);
        (text "p", [ (0, 1, Some "tag") ]);
        ( text "append body",
          [ (0, 6, Some "keyword"); (6, 11, Some "variable") ] );
        ( text "prepend head",
          [ (0, 7, Some "keyword"); (7, 12, Some "variable") ] );
        ( text "include:markdown-it README.md",
          [ (0, 7, Some "keyword"); (7, 29, Some "string") ] );
        ( text "include ./file",
          [ (0, 7, Some "keyword"); (7, 14, Some "string") ] );
        (text "include", [ (0, 7, Some "keyword") ]);
        (text "p", [ (0, 1, Some "tag") ]);
        (text ":markdown-it", [ (0, 12, Some "atom") ]);
        ( text "  p still a tag",
          [ (0, 2, Some "indent"); (2, 3, Some "tag"); (3, 15, Some "string") ]
        );
        (text "// comment", [ (0, 10, Some "comment") ]);
        ( text "\009//- hidden",
          [ (0, 1, Some "indent"); (1, 11, Some "comment") ] );
        ( text "\009\009p not an indented comment",
          [ (0, 2, Some "indent"); (2, 3, Some "tag"); (3, 27, Some "string") ]
        );
        ( text "- const x = 0",
          [
            (0, 1, Some "punctuation");
            (1, 2, None);
            (2, 7, Some "keyword");
            (7, 8, None);
            (8, 9, Some "def");
            (9, 10, None);
            (10, 11, Some "operator");
            (11, 12, None);
            (12, 13, Some "number");
          ] );
        ( text "= x",
          [ (0, 1, Some "punctuation"); (1, 2, None); (2, 3, Some "variable") ]
        );
        ( text "!= x",
          [ (0, 2, Some "punctuation"); (2, 3, None); (3, 4, Some "variable") ]
        );
        ( text "mixin message(x)",
          [
            (0, 5, Some "keyword");
            (5, 6, None);
            (6, 13, Some "variable");
            (13, 14, None);
            (14, 15, Some "variable");
            (15, 16, None);
          ] );
        ( text "while x > 0",
          [
            (0, 5, Some "keyword");
            (5, 6, None);
            (6, 7, Some "variable");
            (7, 8, None);
            (8, 9, Some "operator");
            (9, 10, None);
            (10, 11, Some "number");
          ] );
        ( text "if x",
          [ (0, 2, Some "keyword"); (2, 3, None); (3, 4, Some "variable") ] );
        ( text "unless false",
          [ (0, 6, Some "keyword"); (6, 7, None); (7, 12, Some "atom") ] );
        ( text "else if ready",
          [ (0, 7, Some "keyword"); (7, 8, None); (8, 13, Some "variable") ] );
        (text "else", [ (0, 4, Some "keyword") ]);
        ( text "case thing",
          [ (0, 4, Some "keyword"); (4, 5, None); (5, 10, Some "variable") ] );
        ( text "  when 1: p one",
          [
            (0, 2, Some "indent");
            (2, 6, Some "keyword");
            (6, 7, None);
            (7, 8, Some "number");
            (8, 10, Some "colon");
            (10, 11, Some "tag");
            (11, 15, Some "string");
          ] );
        ( text "  when {a: 1}: p object",
          [
            (0, 2, Some "indent");
            (2, 6, Some "keyword");
            (6, 7, None);
            (7, 8, None);
            (8, 9, Some "variable");
            (9, 11, Some "colon");
            (11, 12, Some "tag");
            (12, 13, None);
            (13, 15, Some "colon");
            (15, 16, Some "tag");
            (16, 23, Some "string");
          ] );
        ( text "  default: p none",
          [
            (0, 2, Some "indent");
            (2, 9, Some "keyword");
            (9, 11, Some "colon");
            (11, 12, Some "tag");
            (12, 17, Some "string");
          ] );
        (text "ifx", [ (0, 3, Some "tag") ]);
        ( text "-   each a, i in values",
          [
            (0, 8, Some "keyword");
            (8, 13, Some "variable");
            (13, 16, Some "keyword");
            (16, 17, None);
            (17, 23, Some "variable");
          ] );
        ( text "for item in thing",
          [
            (0, 3, Some "keyword");
            (3, 8, Some "variable");
            (8, 11, Some "keyword");
            (11, 12, None);
            (12, 17, Some "variable");
          ] );
        (text "each nope", [ (0, 4, Some "keyword"); (4, 9, Some "variable") ]);
        (text "p", [ (0, 1, Some "tag") ]);
        (text "each", [ (0, 4, Some "keyword") ]);
        (text "p", [ (0, 1, Some "tag") ]);
        ( text "each a  in values",
          [
            (0, 4, Some "keyword");
            (4, 7, Some "variable");
            (7, 10, Some "keyword");
            (10, 11, None);
            (11, 17, Some "variable");
          ] );
        ( text "each a\009in values",
          [ (0, 4, Some "keyword"); (4, 16, Some "variable") ] );
      ] );
    ( "delegation and retries",
      [
        ( text "#{name}",
          [
            (0, 2, Some "punctuation");
            (2, 6, Some "variable");
            (6, 7, Some "punctuation");
          ] );
        ( text "#{ {answer: 42}.answer }",
          [
            (0, 2, Some "punctuation");
            (2, 3, None);
            (3, 4, None);
            (4, 10, Some "variable");
            (10, 11, None);
            (11, 12, None);
            (12, 14, Some "number");
            (14, 15, None);
            (15, 16, None);
            (16, 22, Some "variable");
            (22, 23, None);
            (23, 24, Some "punctuation");
          ] );
        ( text "#{call('}')}",
          [
            (0, 2, Some "punctuation");
            (2, 6, Some "variable");
            (6, 7, None);
            (7, 10, Some "string");
            (10, 11, None);
            (11, 12, Some "punctuation");
          ] );
        (text "#{", [ (0, 2, Some "punctuation") ]);
        (text "", []);
        ( text "{a: 1}",
          [
            (0, 1, None);
            (1, 2, Some "variable");
            (2, 3, None);
            (3, 4, None);
            (4, 5, Some "number");
            (5, 6, None);
          ] );
        (text "}", [ (0, 1, Some "punctuation") ]);
        ( text "+name(a, fn(2))(title='t')",
          [
            (0, 5, Some "variable");
            (5, 6, None);
            (6, 7, Some "variable");
            (7, 8, None);
            (8, 9, None);
            (9, 11, Some "variable");
            (11, 12, None);
            (12, 13, Some "number");
            (13, 14, None);
            (14, 15, None);
            (15, 16, Some "punctuation");
            (16, 21, Some "attribute");
            (21, 22, Some "operator");
            (22, 25, Some "string");
            (25, 26, Some "punctuation");
          ] );
        ( text "+name(title='t')",
          [
            (0, 5, Some "variable");
            (5, 6, Some "punctuation");
            (6, 11, Some "attribute");
            (11, 12, Some "operator");
            (12, 15, Some "string");
            (15, 16, Some "punctuation");
          ] );
        (text "+name()", [ (0, 5, Some "variable"); (5, 6, None); (6, 7, None) ]);
        (text "+name", [ (0, 5, Some "variable") ]);
        ( text "+#{which}(value)",
          [
            (0, 3, Some "punctuation");
            (3, 8, Some "variable");
            (8, 9, Some "punctuation");
            (9, 9, None);
            (9, 10, None);
            (10, 15, Some "variable");
            (15, 16, None);
          ] );
        ( text "+#{which}(foo='bar')",
          [
            (0, 3, Some "punctuation");
            (3, 8, Some "variable");
            (8, 9, Some "punctuation");
            (9, 9, None);
            (9, 10, Some "punctuation");
            (10, 13, Some "attribute");
            (13, 14, Some "operator");
            (14, 19, Some "string");
            (19, 20, Some "punctuation");
          ] );
        ( text "+#{which} next",
          [
            (0, 3, Some "punctuation");
            (3, 8, Some "variable");
            (8, 9, Some "punctuation");
            (9, 9, None);
            (9, 14, Some "string");
          ] );
        ( text "div&attributes(obj)",
          [
            (0, 3, Some "tag");
            (3, 14, Some "keyword");
            (14, 15, None);
            (15, 18, Some "variable");
            (18, 19, None);
          ] );
        (text "div&attributes", [ (0, 3, Some "tag"); (3, 14, Some "keyword") ]);
        ( text "div&attributesx",
          [ (0, 3, Some "tag"); (3, 4, None); (4, 15, Some "tag") ] );
        ( text "p!= <span",
          [
            (0, 1, Some "tag");
            (1, 3, Some "punctuation");
            (3, 4, None);
            (4, 5, Some "operator");
            (5, 9, Some "variable");
          ] );
        ( text "p= '\240\159\152\128'",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, None);
            (3, 7, Some "string");
          ] );
        ( text "- /* open",
          [ (0, 1, Some "punctuation"); (1, 2, None); (2, 9, Some "comment") ]
        );
        (text "p", [ (0, 1, Some "tag") ]);
        ( text "- close */ encoded",
          [
            (0, 1, Some "punctuation");
            (1, 10, Some "comment");
            (10, 11, None);
            (11, 18, Some "variable");
          ] );
      ] );
    ( "attribute expressions",
      [
        ( text "input(disabled checked)",
          [
            (0, 5, Some "tag");
            (5, 6, Some "punctuation");
            (6, 22, Some "attribute");
            (22, 23, Some "punctuation");
          ] );
        ( text "p(a b, c)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 5, Some "attribute");
            (5, 6, None);
            (6, 8, Some "attribute");
            (8, 9, Some "punctuation");
          ] );
        ( text "p(title='hi' id=\"x\")",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 7, Some "attribute");
            (7, 8, Some "operator");
            (8, 12, Some "string");
            (12, 13, None);
            (13, 15, Some "attribute");
            (15, 16, Some "operator");
            (16, 19, Some "string");
            (19, 20, Some "punctuation");
          ] );
        ( text "p( title = 'a', data-id != value, class=names selected=true )",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 9, Some "attribute");
            (9, 10, Some "operator");
            (10, 11, None);
            (11, 14, Some "string");
            (14, 15, None);
            (15, 16, None);
            (16, 24, Some "attribute");
            (24, 26, Some "operator");
            (26, 27, None);
            (27, 32, Some "variable");
            (32, 33, None);
            (33, 34, None);
            (34, 39, Some "attribute");
            (39, 40, Some "operator");
            (40, 45, Some "variable");
            (45, 46, None);
            (46, 54, Some "attribute");
            (54, 55, Some "operator");
            (55, 59, Some "atom");
            (59, 60, None);
            (60, 61, Some "punctuation");
          ] );
        ( text "p(a=1 + 2 b=3)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "number");
            (5, 6, None);
            (6, 7, Some "operator");
            (7, 8, None);
            (8, 9, Some "number");
            (9, 10, None);
            (10, 11, Some "attribute");
            (11, 12, Some "operator");
            (12, 13, Some "number");
            (13, 14, Some "punctuation");
          ] );
        ( text "p(a=!condition b=0)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "operator");
            (5, 14, Some "variable");
            (14, 15, None);
            (15, 16, Some "attribute");
            (16, 17, Some "operator");
            (17, 18, Some "number");
            (18, 19, Some "punctuation");
          ] );
        ( text "p(a=typeof x b=0)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 10, Some "keyword");
            (10, 11, None);
            (11, 12, Some "variable");
            (12, 13, None);
            (13, 14, Some "attribute");
            (14, 15, Some "operator");
            (15, 16, Some "number");
            (16, 17, Some "punctuation");
          ] );
        ( text "p(a=(first && second) b=2)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, None);
            (5, 10, Some "variable");
            (10, 11, None);
            (11, 13, Some "operator");
            (13, 14, None);
            (14, 20, Some "variable");
            (20, 21, None);
            (21, 22, None);
            (22, 23, Some "attribute");
            (23, 24, Some "operator");
            (24, 25, Some "number");
            (25, 26, Some "punctuation");
          ] );
        ( text "p(a=fn([a, b], {k: 2}) b=3)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 6, Some "variable");
            (6, 7, None);
            (7, 8, None);
            (8, 9, Some "variable");
            (9, 10, None);
            (10, 11, None);
            (11, 12, Some "variable");
            (12, 13, None);
            (13, 14, None);
            (14, 15, None);
            (15, 16, None);
            (16, 17, Some "property");
            (17, 18, None);
            (18, 19, None);
            (19, 20, Some "number");
            (20, 21, None);
            (21, 22, None);
            (22, 23, None);
            (23, 24, Some "attribute");
            (24, 25, Some "operator");
            (25, 26, Some "number");
            (26, 27, Some "punctuation");
          ] );
        ( text "p(a=[1,, 3] b={...obj, k: 1} c=/x+/g d=`hi` e)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, None);
            (5, 6, Some "number");
            (6, 7, None);
            (7, 8, None);
            (8, 9, None);
            (9, 10, Some "number");
            (10, 11, None);
            (11, 12, None);
            (12, 13, Some "attribute");
            (13, 14, Some "operator");
            (14, 15, None);
            (15, 18, Some "meta");
            (18, 21, Some "variable");
            (21, 22, None);
            (22, 23, None);
            (23, 24, Some "property");
            (24, 25, None);
            (25, 26, None);
            (26, 27, Some "number");
            (27, 28, None);
            (28, 29, None);
            (29, 30, Some "attribute");
            (30, 31, Some "operator");
            (31, 36, Some "string.special");
            (36, 37, None);
            (37, 38, Some "attribute");
            (38, 39, Some "operator");
            (39, 43, Some "string.special");
            (43, 44, None);
            (44, 45, Some "attribute");
            (45, 46, Some "punctuation");
          ] );
        ( text "p(a=x?.y b=x?.[key] c=x?.(key) d=x ?? fallback z)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 7, None);
            (7, 8, Some "property");
            (8, 9, None);
            (9, 10, Some "attribute");
            (10, 11, Some "operator");
            (11, 12, Some "variable");
            (12, 14, None);
            (14, 15, None);
            (15, 18, Some "variable");
            (18, 19, None);
            (19, 20, None);
            (20, 21, Some "attribute");
            (21, 22, Some "operator");
            (22, 23, Some "variable");
            (23, 25, None);
            (25, 26, None);
            (26, 29, Some "variable");
            (29, 30, None);
            (30, 31, None);
            (31, 32, Some "attribute");
            (32, 33, Some "operator");
            (33, 34, Some "variable");
            (34, 35, None);
            (35, 37, Some "operator");
            (37, 38, None);
            (38, 46, Some "variable");
            (46, 47, None);
            (47, 48, Some "attribute");
            (48, 49, Some "punctuation");
          ] );
        ( text "p(a=() => 1 b=(x) => x + 1 c=function () { return 1 } d)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, None);
            (5, 6, None);
            (6, 7, None);
            (7, 9, Some "operator");
            (9, 10, None);
            (10, 11, Some "number");
            (11, 12, None);
            (12, 13, Some "attribute");
            (13, 14, Some "operator");
            (14, 15, None);
            (15, 16, Some "variable");
            (16, 17, None);
            (17, 18, None);
            (18, 20, Some "operator");
            (20, 21, None);
            (21, 22, Some "variable");
            (22, 23, None);
            (23, 24, Some "operator");
            (24, 25, None);
            (25, 26, Some "number");
            (26, 27, None);
            (27, 28, Some "attribute");
            (28, 29, Some "operator");
            (29, 37, Some "keyword");
            (37, 38, None);
            (38, 39, None);
            (39, 40, None);
            (40, 41, None);
            (41, 42, None);
            (42, 43, None);
            (43, 49, Some "keyword");
            (49, 50, None);
            (50, 51, Some "number");
            (51, 52, None);
            (52, 53, None);
            (53, 54, None);
            (54, 55, Some "attribute");
            (55, 56, Some "punctuation");
          ] );
        ( text "p(a=new Date() b=class {} c=async x => x d=x instanceof Thing e)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 7, Some "keyword");
            (7, 8, None);
            (8, 12, Some "variable");
            (12, 13, None);
            (13, 14, None);
            (14, 15, None);
            (15, 16, Some "attribute");
            (16, 17, Some "operator");
            (17, 22, Some "keyword");
            (22, 23, None);
            (23, 24, None);
            (24, 25, None);
            (25, 26, None);
            (26, 27, Some "attribute");
            (27, 28, Some "operator");
            (28, 33, Some "keyword");
            (33, 34, None);
            (34, 36, Some "attribute");
            (36, 38, Some "operator");
            (38, 39, None);
            (39, 40, Some "variable");
            (40, 41, None);
            (41, 42, Some "variable");
            (42, 43, Some "operator");
            (43, 44, Some "variable");
            (44, 45, None);
            (45, 55, Some "keyword");
            (55, 56, None);
            (56, 61, Some "variable");
            (61, 62, None);
            (62, 63, Some "variable");
            (63, 64, Some "punctuation");
          ] );
        ( text "p(a=left ? middle : right b=0)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 8, Some "variable");
            (8, 9, None);
            (9, 10, Some "operator");
            (10, 11, None);
            (11, 17, Some "variable");
            (17, 18, None);
            (18, 19, None);
            (19, 20, None);
            (20, 25, Some "variable");
            (25, 26, None);
            (26, 27, Some "attribute");
            (27, 28, Some "operator");
            (28, 29, Some "number");
            (29, 30, Some "punctuation");
          ] );
        ( text "p(a=left ? middle other=value)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 8, Some "variable");
            (8, 9, None);
            (9, 10, Some "operator");
            (10, 11, None);
            (11, 17, Some "variable");
            (17, 18, None);
            (18, 23, Some "variable");
            (23, 24, Some "operator");
            (24, 29, Some "variable");
            (29, 30, Some "punctuation");
          ] );
        ( text "p(a=x ? 1 : () => {} b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 6, None);
            (6, 7, Some "operator");
            (7, 8, None);
            (8, 9, Some "number");
            (9, 10, None);
            (10, 11, None);
            (11, 12, None);
            (12, 13, None);
            (13, 14, None);
            (14, 15, None);
            (15, 17, Some "operator");
            (17, 18, None);
            (18, 19, None);
            (19, 20, None);
            (20, 21, None);
            (21, 22, Some "attribute");
            (22, 23, Some "operator");
            (23, 24, Some "number");
            (24, 25, Some "punctuation");
          ] );
        ( text "p(a=`before ${foo} after` b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 14, Some "string.special");
            (14, 17, Some "variable");
            (17, 18, Some "string.special");
            (18, 19, None);
            (19, 25, Some "string.special");
            (25, 26, None);
            (26, 27, Some "attribute");
            (27, 28, Some "operator");
            (28, 29, Some "number");
            (29, 30, Some "punctuation");
          ] );
        ( text "p(disabled, checked=true id=x)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 10, Some "attribute");
            (10, 11, None);
            (11, 19, Some "attribute");
            (19, 20, Some "operator");
            (20, 24, Some "atom");
            (24, 25, None);
            (25, 27, Some "variable");
            (27, 28, Some "operator");
            (28, 29, Some "variable");
            (29, 30, Some "punctuation");
          ] );
        ( text "p(a! = true id=x)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, None);
            (5, 6, Some "operator");
            (6, 7, None);
            (7, 11, Some "atom");
            (11, 12, None);
            (12, 14, Some "attribute");
            (14, 15, Some "operator");
            (15, 16, Some "variable");
            (16, 17, Some "punctuation");
          ] );
        ( text "p(a=x; var y=1 b=2)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 6, None);
            (6, 7, None);
            (7, 12, Some "attribute");
            (12, 13, Some "operator");
            (13, 14, Some "number");
            (14, 15, None);
            (15, 16, Some "attribute");
            (16, 17, Some "operator");
            (17, 18, Some "number");
            (18, 19, Some "punctuation");
          ] );
        ( text "p(a=super b=2)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 9, Some "keyword");
            (9, 10, None);
            (10, 11, Some "variable");
            (11, 12, Some "operator");
            (12, 13, Some "number");
            (13, 14, Some "punctuation");
          ] );
        ( text "p(a=x => y => y b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 6, None);
            (6, 8, Some "operator");
            (8, 9, None);
            (9, 10, Some "def");
            (10, 11, None);
            (11, 13, Some "operator");
            (13, 14, None);
            (14, 15, Some "variableName.local");
            (15, 16, None);
            (16, 17, Some "attribute");
            (17, 18, Some "operator");
            (18, 19, Some "number");
            (19, 20, Some "punctuation");
          ] );
        ( text "p(a=function* f() {} b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 12, Some "keyword");
            (12, 13, Some "keyword");
            (13, 14, None);
            (14, 15, Some "def");
            (15, 16, None);
            (16, 17, None);
            (17, 18, None);
            (18, 19, None);
            (19, 20, None);
            (20, 21, None);
            (21, 22, Some "attribute");
            (22, 23, Some "operator");
            (23, 24, Some "number");
            (24, 25, Some "punctuation");
          ] );
        ( text "p(a=class extends base.Nested {} b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 9, Some "keyword");
            (9, 10, None);
            (10, 17, Some "keyword");
            (17, 18, None);
            (18, 22, Some "variable");
            (22, 23, None);
            (23, 29, Some "property");
            (29, 30, None);
            (30, 31, None);
            (31, 32, None);
            (32, 33, None);
            (33, 34, Some "attribute");
            (34, 35, Some "operator");
            (35, 36, Some "number");
            (36, 37, Some "punctuation");
          ] );
        ( text "p(a=({a() {}, get b() {}}) b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, None);
            (5, 6, None);
            (6, 7, Some "property");
            (7, 8, None);
            (8, 9, None);
            (9, 10, None);
            (10, 11, None);
            (11, 12, None);
            (12, 13, None);
            (13, 14, None);
            (14, 17, Some "property");
            (17, 18, None);
            (18, 19, Some "property");
            (19, 20, None);
            (20, 21, None);
            (21, 22, None);
            (22, 23, None);
            (23, 24, None);
            (24, 25, None);
            (25, 26, None);
            (26, 27, None);
            (27, 28, Some "attribute");
            (28, 29, Some "operator");
            (29, 30, Some "number");
            (30, 31, Some "punctuation");
          ] );
        ( text "p(a=x &&= y b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 6, None);
            (6, 8, Some "operator");
            (8, 9, Some "operator");
            (9, 10, None);
            (10, 11, Some "variable");
            (11, 12, None);
            (12, 13, Some "attribute");
            (13, 14, Some "operator");
            (14, 15, Some "number");
            (15, 16, Some "punctuation");
          ] );
        ( text "p(a=x **= y b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 6, None);
            (6, 8, Some "operator");
            (8, 9, Some "operator");
            (9, 10, None);
            (10, 11, Some "variable");
            (11, 12, None);
            (12, 13, Some "attribute");
            (13, 14, Some "operator");
            (14, 15, Some "number");
            (15, 16, Some "punctuation");
          ] );
        ( text "p(a=import('m') b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 10, Some "keyword");
            (10, 11, None);
            (11, 14, Some "string");
            (14, 15, None);
            (15, 16, None);
            (16, 17, Some "attribute");
            (17, 18, Some "operator");
            (18, 19, Some "number");
            (19, 20, Some "punctuation");
          ] );
        ( text "p(a=new.target b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 7, Some "keyword");
            (7, 8, None);
            (8, 14, Some "keyword");
            (14, 15, None);
            (15, 16, Some "attribute");
            (16, 17, Some "operator");
            (17, 18, Some "number");
            (18, 19, Some "punctuation");
          ] );
        ( text "p(a=foo(,x) b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 7, Some "variable");
            (7, 8, None);
            (8, 9, None);
            (9, 10, Some "variable");
            (10, 11, None);
            (11, 12, None);
            (12, 13, Some "variable");
            (13, 14, Some "operator");
            (14, 15, Some "number");
            (15, 16, Some "punctuation");
          ] );
        ( text "p(a=1__2 b=1)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 8, Some "number");
            (8, 9, None);
            (9, 10, Some "variable");
            (10, 11, Some "operator");
            (11, 12, Some "number");
            (12, 13, Some "punctuation");
          ] );
        ( text "p(a=left /* comment */ b=right)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 8, Some "variable");
            (8, 9, None);
            (9, 22, Some "comment");
            (22, 23, None);
            (23, 24, Some "attribute");
            (24, 25, Some "operator");
            (25, 30, Some "variable");
            (30, 31, Some "punctuation");
          ] );
        ( text "p(a=x /*",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 5, Some "variable");
            (5, 6, None);
            (6, 8, Some "comment");
          ] );
        ( text " comment */ b=y)",
          [
            (0, 11, Some "comment");
            (11, 12, None);
            (12, 13, Some "attribute");
            (13, 14, Some "operator");
            (14, 15, Some "variable");
            (15, 16, Some "punctuation");
          ] );
        ( text "p(a=",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
          ] );
        (text "", []);
        ( text "  [1, {b: 2}]",
          [
            (0, 2, None);
            (2, 3, None);
            (3, 4, Some "number");
            (4, 5, None);
            (5, 6, None);
            (6, 7, None);
            (7, 8, Some "property");
            (8, 9, None);
            (9, 10, None);
            (10, 11, Some "number");
            (11, 12, None);
            (12, 13, None);
          ] );
        ( text "  b='end')",
          [
            (0, 2, None);
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 9, Some "string");
            (9, 10, Some "punctuation");
          ] );
        ( text "script(type=\"text/plain\").",
          [
            (0, 6, Some "tag");
            (6, 7, Some "punctuation");
            (7, 11, Some "attribute");
            (11, 12, Some "operator");
            (12, 24, Some "string");
            (24, 25, Some "punctuation");
            (25, 26, Some "dot");
          ] );
        ( text "  p still a tag",
          [ (0, 2, Some "indent"); (2, 3, Some "tag"); (3, 15, Some "string") ]
        );
        ( text "p(a='bad b=0)",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 3, Some "attribute");
            (3, 4, Some "operator");
            (4, 13, Some "string");
          ] );
        (text "p", [ (0, 1, Some "variable") ]);
        ( text "x='done' y=3)",
          [
            (0, 1, Some "variable");
            (1, 2, Some "operator");
            (2, 8, Some "string");
            (8, 9, None);
            (9, 10, Some "variable");
            (10, 11, Some "operator");
            (11, 12, Some "number");
            (12, 13, Some "punctuation");
          ] );
      ] );
  ]

let forks =
  [
    ( "attribute nesting",
      [
        ( text "p(id=[",
          [
            (0, 1, Some "tag");
            (1, 2, Some "punctuation");
            (2, 4, Some "attribute");
            (4, 5, Some "operator");
            (5, 6, None);
          ] );
        ( text "{key: 2}",
          [
            (0, 1, None);
            (1, 4, Some "property");
            (4, 5, None);
            (5, 6, None);
            (6, 7, Some "number");
            (7, 8, None);
          ] );
      ],
      [
        ( text "  ] title='hi')",
          [
            (0, 2, None);
            (2, 3, None);
            (3, 4, None);
            (4, 9, Some "attribute");
            (9, 10, Some "operator");
            (10, 14, Some "string");
            (14, 15, Some "punctuation");
          ] );
        (text "p", [ (0, 1, Some "tag") ]);
      ],
      [
        ( text "  3] class='c')",
          [
            (0, 2, None);
            (2, 3, Some "number");
            (3, 4, None);
            (4, 5, None);
            (5, 10, Some "keyword");
            (10, 11, Some "operator");
            (11, 14, Some "string");
            (14, 15, Some "punctuation");
          ] );
        (text "p", [ (0, 1, Some "tag") ]);
      ] );
    ( "interpolation and JavaScript comment",
      [
        ( text "#{ {key: /* comment",
          [
            (0, 2, Some "punctuation");
            (2, 3, None);
            (3, 4, None);
            (4, 7, Some "variable");
            (7, 8, None);
            (8, 9, None);
            (9, 19, Some "comment");
          ] );
      ],
      [
        ( text "  */ 1} }",
          [
            (0, 4, Some "comment");
            (4, 5, None);
            (5, 6, Some "number");
            (6, 7, None);
            (7, 8, None);
            (8, 9, Some "punctuation");
          ] );
      ],
      [
        (text "still comment", [ (0, 13, Some "comment") ]);
        ( text "  */ true} }",
          [
            (0, 4, Some "comment");
            (4, 5, None);
            (5, 9, Some "atom");
            (9, 10, None);
            (10, 11, None);
            (11, 12, Some "punctuation");
          ] );
      ] );
    ( "dynamic mixin continuation",
      [
        ( text "+#{selected}",
          [
            (0, 3, Some "punctuation");
            (3, 11, Some "variable");
            (11, 12, Some "punctuation");
          ] );
      ],
      [
        ( text "(a)",
          [ (0, 0, None); (0, 1, None); (1, 2, Some "variable"); (2, 3, None) ]
        );
      ],
      [
        ( text "(a)",
          [
            (0, 1, Some "punctuation");
            (1, 2, Some "attribute");
            (2, 3, Some "punctuation");
          ] );
      ] );
    ( "pending rest of line",
      [ (text "include", [ (0, 7, Some "keyword") ]) ],
      [ (text "p", [ (0, 1, Some "tag") ]) ],
      [ (text "div", [ (0, 3, Some "tag") ]) ] );
  ]
