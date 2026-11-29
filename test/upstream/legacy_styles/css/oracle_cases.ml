(* Generated from CodeMirror legacy-modes 6.5.5 at cee55a6909d5497a48960d19ed7d53ce8e5d59a7. *)

let indent_inputs = [ ""; "}"; ")"; "{"; "  }"; "selector" ]

let cases =
  [
    ( "css",
      [
        ( "article#main > ._lead::before, x[lang|=\"en\"], y~=z {",
          [
            (7, Some "tag");
            (12, Some "builtin");
            (13, None);
            (14, None);
            (15, None);
            (21, Some "qualifier");
            (22, None);
            (23, None);
            (29, Some "variableName.constant");
            (30, None);
            (31, None);
            (32, Some "tag");
            (33, None);
            (37, Some "tag");
            (39, None);
            (43, Some "string");
            (44, None);
            (45, None);
            (46, None);
            (47, Some "tag");
            (49, None);
            (50, Some "tag");
            (51, None);
            (52, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "\tCOLOR: rebeccapurple; background: url(https://example.test/a.png);",
          [
            (1, None);
            (6, Some "property");
            (7, None);
            (8, None);
            (21, Some "keyword");
            (22, None);
            (23, None);
            (33, Some "property");
            (34, None);
            (35, None);
            (38, Some "variableName.function");
            (39, None);
            (65, Some "string");
            (66, None);
            (67, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  border-color: #abcdef #AbCd #01234567 #102 #99 #nothex; z-index: \
           -9.5;",
          [
            (2, None);
            (14, Some "property");
            (15, None);
            (16, None);
            (23, Some "atom");
            (24, None);
            (29, Some "atom");
            (30, None);
            (39, Some "atom");
            (40, None);
            (44, Some "atom");
            (45, None);
            (48, Some "error");
            (49, None);
            (56, Some "error");
            (57, None);
            (58, None);
            (65, Some "property");
            (66, None);
            (67, None);
            (71, Some "number");
            (72, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  --theme-color: var(--theme, RED); -webkit-appearance: none ! \
           important;",
          [
            (2, None);
            (15, Some "def");
            (16, None);
            (17, None);
            (20, Some "variableName.function");
            (21, None);
            (28, Some "variableName");
            (29, None);
            (30, None);
            (33, Some "keyword");
            (34, None);
            (35, None);
            (36, None);
            (44, Some "meta");
            (54, Some "property");
            (55, None);
            (56, None);
            (60, Some "atom");
            (61, None);
            (72, Some "keyword");
            (73, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  unknown: 50% / 20px + .3em; *display: inline; zoom: auto;",
          [
            (2, None);
            (9, Some "error");
            (10, None);
            (11, None);
            (14, Some "number");
            (15, None);
            (16, None);
            (17, None);
            (21, Some "number");
            (22, None);
            (23, None);
            (24, None);
            (28, Some "number");
            (29, None);
            (30, None);
            (31, None);
            (38, Some "property");
            (39, None);
            (40, None);
            (46, Some "atom");
            (47, None);
            (48, None);
            (52, Some "string.special");
            (53, None);
            (54, None);
            (58, Some "atom");
            (59, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  content: \"hello\\",
          [
            (2, None);
            (9, Some "property");
            (10, None);
            (11, None);
            (18, Some "string");
          ],
          [ 5; 0; 5; 5; 5; 5 ] );
        ( "continued\"; src: url( \"quote\"); /* a comment",
          [
            (10, Some "string");
            (11, None);
            (12, None);
            (15, Some "error");
            (16, None);
            (17, None);
            (20, Some "variableName.function");
            (21, None);
            (22, None);
            (29, Some "string");
            (30, None);
            (31, None);
            (32, None);
            (44, Some "comment");
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "    stays in comment */ opacity: .7;",
          [
            (23, Some "comment");
            (24, None);
            (31, Some "property");
            (32, None);
            (33, None);
            (35, Some "number");
            (36, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  display: -moz-inline-box; font-weight: bold; ?f(x); x(x);",
          [
            (2, None);
            (9, Some "property");
            (10, None);
            (11, None);
            (16, Some "meta");
            (26, Some "variable");
            (27, None);
            (28, None);
            (39, Some "property");
            (40, None);
            (41, None);
            (45, Some "atom");
            (46, None);
            (47, None);
            (49, Some "variableName.function");
            (50, None);
            (51, Some "error");
            (52, None);
            (53, None);
            (54, None);
            (55, Some "error");
            (56, None);
            (57, Some "error");
            (58, None);
            (59, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  #invalid .invalid [] :not(p) ^ ~ += rgba(255, 0, 0, 0.5)",
          [
            (2, None);
            (10, Some "error");
            (11, None);
            (19, Some "error");
            (20, None);
            (21, None);
            (22, None);
            (23, None);
            (24, None);
            (27, Some "variableName.function");
            (28, None);
            (29, Some "error");
            (30, None);
            (31, None);
            (32, None);
            (33, None);
            (34, None);
            (35, None);
            (36, None);
            (37, None);
            (38, None);
            (42, Some "variableName.function");
            (43, None);
            (46, Some "number");
            (47, None);
            (48, None);
            (49, Some "number");
            (50, None);
            (51, None);
            (52, Some "number");
            (53, None);
            (54, None);
            (57, Some "number");
            (58, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ("}", [ (1, None) ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "@media only screen and (min-width: 10px) and (hover: hover) {",
          [
            (6, Some "def");
            (7, None);
            (11, Some "keyword");
            (12, None);
            (18, Some "attribute");
            (19, None);
            (22, Some "keyword");
            (23, None);
            (24, None);
            (33, Some "property");
            (34, None);
            (35, None);
            (39, Some "number");
            (40, None);
            (41, None);
            (44, Some "keyword");
            (45, None);
            (46, None);
            (51, Some "property");
            (52, None);
            (53, None);
            (58, Some "property");
            (59, None);
            (60, None);
            (61, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( " x { color: currentColor; }",
          [
            (1, None);
            (2, Some "tag");
            (3, None);
            (4, None);
            (5, None);
            (10, Some "property");
            (11, None);
            (12, None);
            (24, Some "atom");
            (25, None);
            (26, None);
            (27, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ("}", [ (1, None) ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "@supports (display: grid) or (zoom: fake) { p { word-wrap: \
           break-word } }",
          [
            (9, Some "def");
            (10, None);
            (11, None);
            (18, Some "property");
            (19, None);
            (20, None);
            (24, Some "property");
            (25, None);
            (26, None);
            (28, Some "keyword");
            (29, None);
            (30, None);
            (34, Some "string.special");
            (35, None);
            (36, None);
            (40, Some "error");
            (41, None);
            (42, None);
            (43, None);
            (44, None);
            (45, Some "tag");
            (46, None);
            (47, None);
            (48, None);
            (57, Some "property");
            (58, None);
            (59, None);
            (69, Some "atom");
            (70, None);
            (71, None);
            (72, None);
            (73, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@document url-prefix(https://x), domain(x), regexp(\".*\"), URL(x) \
           { main {} }",
          [
            (9, Some "def");
            (10, None);
            (20, Some "variableName.function");
            (21, None);
            (30, Some "string");
            (31, None);
            (32, None);
            (33, None);
            (39, Some "variableName.function");
            (40, None);
            (41, Some "string");
            (42, None);
            (43, None);
            (44, None);
            (50, Some "variableName.function");
            (51, None);
            (55, Some "string");
            (56, None);
            (57, None);
            (58, None);
            (61, Some "variableName.function");
            (62, None);
            (63, Some "string");
            (64, None);
            (65, None);
            (66, None);
            (67, None);
            (71, Some "tag");
            (72, None);
            (73, None);
            (74, None);
            (75, None);
            (76, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@-moz-document domain(a) {}",
          [
            (14, Some "def");
            (15, None);
            (21, Some "variableName.function");
            (22, None);
            (23, Some "string");
            (24, None);
            (25, None);
            (26, None);
            (27, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@font-face { font-family: \"a\"; src: url(x); unknown: 0; }",
          [
            (10, Some "def");
            (11, None);
            (12, None);
            (13, None);
            (24, Some "property");
            (25, None);
            (26, None);
            (29, Some "string");
            (30, None);
            (31, None);
            (34, Some "property");
            (35, None);
            (36, None);
            (39, Some "variableName.function");
            (40, None);
            (41, Some "string");
            (42, None);
            (43, None);
            (44, None);
            (51, Some "error");
            (52, None);
            (53, None);
            (54, Some "number");
            (55, None);
            (56, None);
            (57, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@FONT-FACE { unknown: 0; }",
          [
            (10, Some "def");
            (11, None);
            (12, None);
            (13, None);
            (20, Some "property");
            (21, None);
            (22, None);
            (23, Some "number");
            (24, None);
            (25, None);
            (26, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@counter-style example { system: symbolic; symbols: \"A\"; bad: 1; }",
          [
            (14, Some "def");
            (15, None);
            (22, Some "variable");
            (23, None);
            (24, None);
            (25, None);
            (31, Some "property");
            (32, None);
            (33, None);
            (41, Some "atom");
            (42, None);
            (43, None);
            (50, Some "property");
            (51, None);
            (52, None);
            (55, Some "string");
            (56, None);
            (57, None);
            (60, Some "error");
            (61, None);
            (62, None);
            (63, Some "number");
            (64, None);
            (65, None);
            (66, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@-webkit-keyframes slide { FROM { left: 0 } 50% { left: 5px } TO { \
           left: 10px } }",
          [
            (18, Some "def");
            (19, None);
            (24, Some "variable");
            (25, None);
            (26, None);
            (27, None);
            (31, Some "tag");
            (32, None);
            (33, None);
            (34, None);
            (38, Some "property");
            (39, None);
            (40, None);
            (41, Some "number");
            (42, None);
            (43, None);
            (44, None);
            (47, Some "number");
            (48, None);
            (49, None);
            (50, None);
            (54, Some "property");
            (55, None);
            (56, None);
            (59, Some "number");
            (60, None);
            (61, None);
            (62, None);
            (64, Some "tag");
            (65, None);
            (66, None);
            (67, None);
            (71, Some "property");
            (72, None);
            (73, None);
            (77, Some "number");
            (78, None);
            (79, None);
            (80, None);
            (81, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@charset \"UTF-8\"; @page :left { margin: 0px; } @import \"a.css\" \
           screen;",
          [
            (8, Some "def");
            (9, None);
            (16, Some "string");
            (17, None);
            (18, None);
            (23, Some "def");
            (24, None);
            (25, None);
            (29, Some "tag");
            (30, None);
            (31, None);
            (32, None);
            (38, Some "property");
            (39, None);
            (40, None);
            (43, Some "number");
            (44, None);
            (45, None);
            (46, None);
            (47, None);
            (54, Some "def");
            (55, None);
            (62, Some "string");
            (63, None);
            (69, Some "attribute");
            (70, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "🤦{ content: \"🤦\"; …x(y); color: red}",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (11, Some "property");
            (12, None);
            (13, None);
            (17, Some "string");
            (18, None);
            (19, None);
            (21, Some "variableName.function");
            (22, None);
            (23, Some "error");
            (24, None);
            (25, None);
            (26, None);
            (31, Some "property");
            (32, None);
            (33, None);
            (36, Some "keyword");
            (37, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "foo .. .-A .- .2 --aa\\b: x",
          [
            (3, Some "tag");
            (4, None);
            (5, None);
            (6, None);
            (7, None);
            (10, Some "qualifier");
            (11, None);
            (12, None);
            (13, None);
            (14, None);
            (16, Some "number");
            (17, None);
            (23, Some "def");
            (24, None);
            (25, None);
            (26, Some "variable");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "@media (screen { a { color: rgb(2; } }",
          [
            (6, Some "def");
            (7, None);
            (8, None);
            (14, Some "atom");
            (15, None);
            (16, None);
            (17, None);
            (18, Some "error");
            (19, None);
            (20, None);
            (21, None);
            (26, Some "property");
            (27, None);
            (28, None);
            (31, Some "variableName.function");
            (32, None);
            (33, Some "number");
            (34, None);
            (35, None);
            (36, None);
            (37, None);
            (38, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "a { content: url(unfinished",
          [
            (1, Some "tag");
            (2, None);
            (3, None);
            (4, None);
            (11, Some "property");
            (12, None);
            (13, None);
            (16, Some "variableName.function");
            (17, None);
            (27, Some "string");
          ],
          [ 3; 3; 0; 3; 3; 3 ] );
        ( " continued) }",
          [ (10, Some "string"); (11, None); (12, None); (13, None) ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "a { content: url(open",
          [
            (1, Some "tag");
            (2, None);
            (3, None);
            (4, None);
            (11, Some "property");
            (12, None);
            (13, None);
            (16, Some "variableName.function");
            (17, None);
            (21, Some "string");
          ],
          [ 3; 3; 0; 3; 3; 3 ] );
        ( ") }",
          [ (0, Some "string"); (1, None); (2, None); (3, None) ],
          [ 0; 0; 0; 0; 0; 0 ] );
      ] );
    ( "s_css",
      [
        ( "$base: #0af;",
          [
            (5, Some "def"); (6, None); (7, None); (11, Some "atom"); (12, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( ".card-#{$base} { // line",
          [
            (6, Some "qualifier");
            (8, None);
            (13, Some "variableName.special");
            (14, None);
            (15, None);
            (16, None);
            (17, None);
            (24, Some "comment");
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "\t$color: $base; background: #{$color}; margin: 1px / 2;",
          [
            (1, None);
            (7, Some "def");
            (8, None);
            (9, None);
            (14, Some "variableName.special");
            (15, None);
            (16, None);
            (26, Some "property");
            (27, None);
            (28, None);
            (30, None);
            (36, Some "variableName.special");
            (37, None);
            (38, None);
            (39, None);
            (45, Some "property");
            (46, None);
            (47, None);
            (50, Some "number");
            (51, None);
            (52, Some "operator");
            (53, None);
            (54, Some "number");
            (55, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ("  /* block", [ (2, None); (10, Some "comment") ], [ 3; 0; 3; 3; 3; 3 ]);
        ( "  comment */ &:hover { color: red }",
          [
            (12, Some "comment");
            (13, None);
            (14, None);
            (15, None);
            (20, Some "variableName.constant");
            (21, None);
            (22, None);
            (23, None);
            (28, Some "property");
            (29, None);
            (30, None);
            (33, Some "keyword");
            (34, None);
            (35, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  font: {",
          [ (2, None); (6, Some "property"); (7, None); (8, None); (9, None) ],
          [ 5; 3; 5; 5; 5; 5 ] );
        ( "    style: italic; name: \"name\";",
          [
            (4, None);
            (9, Some "property");
            (10, None);
            (11, None);
            (17, Some "variableName.constant");
            (18, None);
            (19, None);
            (23, Some "property");
            (24, None);
            (25, None);
            (31, Some "string");
            (32, None);
          ],
          [ 5; 3; 5; 5; 5; 5 ] );
        ("  }", [ (2, None); (3, None) ], [ 3; 0; 3; 3; 3; 3 ]);
        ( "  custom: value; unknown:value; inner { width: ($n + 3px); }",
          [
            (2, None);
            (8, Some "property");
            (9, None);
            (10, None);
            (15, Some "variableName.constant");
            (16, None);
            (17, None);
            (24, Some "tag");
            (25, None);
            (30, Some "variableName.constant");
            (31, None);
            (32, None);
            (37, Some "tag");
            (38, None);
            (39, None);
            (40, None);
            (45, Some "property");
            (46, None);
            (47, None);
            (48, None);
            (50, Some "variableName.special");
            (51, None);
            (52, None);
            (53, None);
            (56, Some "number");
            (57, None);
            (58, None);
            (59, None);
            (60, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  @media screen { color: blue; }",
          [
            (2, None);
            (8, Some "def");
            (9, None);
            (15, Some "attribute");
            (16, None);
            (17, None);
            (18, None);
            (23, Some "property");
            (24, None);
            (25, None);
            (29, Some "keyword");
            (30, None);
            (31, None);
            (32, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  #id .some#{$len+bad} { top: 1px; }",
          [
            (2, None);
            (5, Some "builtin");
            (6, None);
            (11, Some "qualifier");
            (13, None);
            (17, Some "variableName.special");
            (18, Some "error");
            (21, Some "variable");
            (22, None);
            (23, None);
            (24, None);
            (25, None);
            (28, Some "property");
            (29, None);
            (30, None);
            (33, Some "number");
            (34, None);
            (35, None);
            (36, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ("}", [ (1, None) ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "q { background: url(x); $: 0; }",
          [
            (1, Some "tag");
            (2, None);
            (3, None);
            (4, None);
            (14, Some "property");
            (15, None);
            (16, None);
            (19, Some "variableName.function");
            (20, None);
            (21, Some "string");
            (22, None);
            (23, None);
            (24, None);
            (25, Some "def");
            (26, None);
            (27, None);
            (28, Some "number");
            (29, None);
            (30, None);
            (31, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
      ] );
    ( "less",
      [
        ( "@name: #123;",
          [
            (5, Some "def"); (6, None); (7, None); (11, Some "atom"); (12, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( ".@{name} { // line",
          [
            (1, None);
            (3, None);
            (7, Some "variable");
            (8, None);
            (9, None);
            (10, None);
            (11, None);
            (18, Some "comment");
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  &:hover { color: @name; }",
          [
            (2, None);
            (3, Some "atom");
            (4, None);
            (9, Some "variableName.constant");
            (10, None);
            (11, None);
            (12, None);
            (17, Some "property");
            (18, None);
            (19, None);
            (24, Some "variableName");
            (25, None);
            (26, None);
            (27, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  width: (@width / 2); bogus: 1; .nested {}",
          [
            (2, None);
            (7, Some "property");
            (8, None);
            (9, None);
            (10, None);
            (16, Some "variableName");
            (17, None);
            (18, Some "operator");
            (19, None);
            (20, Some "number");
            (21, None);
            (22, None);
            (23, None);
            (28, Some "property");
            (29, None);
            (30, None);
            (31, Some "number");
            (32, None);
            (33, None);
            (40, Some "qualifier");
            (41, None);
            (42, None);
            (43, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  @unknown: @other; @media only screen { margin: 0 }",
          [
            (2, None);
            (10, Some "def");
            (11, None);
            (12, None);
            (18, Some "variableName");
            (19, None);
            (20, None);
            (26, Some "def");
            (27, None);
            (31, Some "keyword");
            (32, None);
            (38, Some "attribute");
            (39, None);
            (40, None);
            (41, None);
            (47, Some "property");
            (48, None);
            (49, None);
            (50, Some "number");
            (51, None);
            (52, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ( "  /* cc */ x: @font-faces;",
          [
            (2, None);
            (10, Some "comment");
            (11, None);
            (12, Some "property");
            (13, None);
            (14, None);
            (25, Some "variableName");
            (26, None);
          ],
          [ 3; 0; 3; 3; 3; 3 ] );
        ("}", [ (1, None) ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "@charset \"UTF-8\"; @namespace svg url(svg); @-oz-keyframes x {}",
          [
            (8, Some "def");
            (9, None);
            (16, Some "string");
            (17, None);
            (18, None);
            (28, Some "def");
            (29, None);
            (32, Some "tag");
            (33, None);
            (36, Some "variableName.function");
            (37, None);
            (40, Some "string");
            (41, None);
            (42, None);
            (43, None);
            (57, Some "variableName");
            (58, None);
            (59, Some "tag");
            (60, None);
            (61, None);
            (62, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@{foo} { @VERSION: 3; @{(x)x#err;} }",
          [
            (2, None);
            (5, Some "variable");
            (6, None);
            (7, None);
            (8, None);
            (9, None);
            (17, Some "def");
            (18, None);
            (19, None);
            (20, Some "number");
            (21, None);
            (22, None);
            (24, None);
            (25, None);
            (26, Some "variable");
            (27, None);
            (28, Some "variable");
            (32, Some "error");
            (33, None);
            (34, None);
            (35, None);
            (36, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
      ] );
    ( "gss",
      [
        ( "@component panel {",
          [
            (10, Some "def");
            (11, None);
            (16, Some "error");
            (17, None);
            (18, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  @component invalid { .a { zoom: 2; color: red; } }",
          [
            (2, None);
            (12, Some "def");
            (13, None);
            (20, Some "error");
            (21, None);
            (22, None);
            (23, None);
            (25, Some "qualifier");
            (26, None);
            (27, None);
            (28, None);
            (32, Some "string.special");
            (33, None);
            (34, None);
            (35, Some "number");
            (36, None);
            (37, None);
            (42, Some "property");
            (43, None);
            (44, None);
            (47, Some "keyword");
            (48, None);
            (49, None);
            (50, None);
            (51, None);
            (52, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  .b { width: 100%; }",
          [
            (2, None);
            (4, Some "qualifier");
            (5, None);
            (6, None);
            (7, None);
            (12, Some "property");
            (13, None);
            (14, None);
            (18, Some "number");
            (19, None);
            (20, None);
            (21, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ("}", [ (1, None) ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "@COMPONENT @example { }",
          [
            (10, Some "def");
            (11, None);
            (19, Some "def");
            (20, None);
            (21, None);
            (22, None);
            (23, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@components { a { unknown: b; } }",
          [
            (11, Some "def");
            (12, None);
            (13, None);
            (14, None);
            (15, Some "tag");
            (16, None);
            (17, None);
            (18, None);
            (25, Some "error");
            (26, None);
            (27, None);
            (28, Some "variable");
            (29, None);
            (30, None);
            (31, None);
            (32, None);
            (33, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@media print { a { color: blue; /* note */ } }",
          [
            (6, Some "def");
            (7, None);
            (12, Some "attribute");
            (13, None);
            (14, None);
            (15, None);
            (16, Some "tag");
            (17, None);
            (18, None);
            (19, None);
            (24, Some "property");
            (25, None);
            (26, None);
            (30, Some "keyword");
            (31, None);
            (32, None);
            (42, Some "comment");
            (43, None);
            (44, None);
            (45, None);
            (46, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
      ] );
    ( "custom",
      [
        ( "CUSTOM: RED; unusual: value; color: red; UPPER: VALUE;",
          [
            (6, Some "property");
            (7, None);
            (8, None);
            (11, Some "keyword");
            (12, None);
            (13, None);
            (20, Some "property");
            (21, None);
            (22, None);
            (27, Some "atom");
            (28, None);
            (29, None);
            (34, Some "property");
            (35, None);
            (36, None);
            (39, Some "variableName.constant");
            (40, None);
            (41, None);
            (46, Some "property");
            (47, None);
            (48, None);
            (53, Some "variableName.constant");
            (54, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@document DIRECT direct { }",
          [
            (9, Some "def");
            (10, None);
            (16, Some "tag");
            (17, None);
            (23, Some "error");
            (24, None);
            (25, None);
            (26, None);
            (27, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "?? : value; custom: ~~ ??? VALUE; /* no */",
          [
            (2, Some "property");
            (3, None);
            (4, None);
            (5, None);
            (10, Some "variableName.constant");
            (11, None);
            (12, None);
            (18, Some "property");
            (19, None);
            (20, None);
            (21, Some "raw");
            (22, Some "raw");
            (23, None);
            (25, Some "variable");
            (26, None);
            (27, None);
            (32, Some "atom");
            (33, None);
            (34, None);
            (35, None);
            (36, None);
            (37, None);
            (39, Some "tag");
            (40, None);
            (41, None);
            (42, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "custom: %continued",
          [
            (6, Some "property");
            (7, None);
            (8, None);
            (9, Some "special");
            (18, Some "special");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( " to here% ;",
          [ (9, Some "special"); (10, None); (11, None) ],
          [ 0; 0; 0; 0; 0; 0 ] );
      ] );
  ]

let keywords =
  [
    (444, 314908942);
    (148, 504040848);
    (9, 1022861732);
    (519, 411615793);
    (1237, 191489348);
  ]
