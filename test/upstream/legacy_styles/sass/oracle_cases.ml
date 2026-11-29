(* Generated from CodeMirror legacy-modes 6.5.5 at cee55a6909d5497a48960d19ed7d53ce8e5d59a7. *)

let indent_inputs = [ ""; "}"; ")"; "{"; "  }"; "selector" ]

let cases =
  [
    ( "sass",
      [
        ( "$theme: red",
          [
            (6, Some "variable-2");
            (7, Some "operator");
            (8, None);
            (11, Some "keyword");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "@mixin box($size)",
          [
            (6, Some "def");
            (7, None);
            (10, Some "tag");
            (11, Some "operator");
            (16, Some "variable-2");
            (17, Some "operator");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "\tfont:",
          [ (1, None); (5, Some "property"); (6, Some "operator") ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "\t\tfamily: Arial",
          [
            (1, None);
            (2, None);
            (8, Some "property");
            (9, Some "operator");
            (10, None);
            (15, Some "tag");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "\t\tstyle: italic",
          [
            (1, None);
            (2, None);
            (7, Some "property");
            (8, Some "operator");
            (9, None);
            (15, Some "atom");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  width: -10px",
          [
            (1, None);
            (2, None);
            (7, Some "property");
            (8, Some "operator");
            (9, None);
            (12, Some "number");
            (14, Some "unit");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  opacity: .5",
          [
            (1, None);
            (2, None);
            (9, Some "property");
            (10, Some "operator");
            (11, None);
            (13, Some "number");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "  color: #aBcDeF #abc #abz",
          [
            (1, None);
            (2, None);
            (7, Some "property");
            (8, Some "operator");
            (9, None);
            (16, Some "number");
            (17, None);
            (21, Some "number");
            (22, None);
            (26, Some "tag");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  outline: thin solid BLUE",
          [
            (1, None);
            (2, None);
            (9, Some "property");
            (10, Some "operator");
            (11, None);
            (15, Some "atom");
            (16, None);
            (21, Some "atom");
            (22, None);
            (26, Some "keyword");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  background: url(https://x/a.png)",
          [
            (1, None);
            (2, None);
            (12, Some "property");
            (13, Some "operator");
            (14, None);
            (17, Some "atom");
            (18, Some "operator");
            (18, Some "string");
            (19, Some "string");
            (20, Some "string");
            (21, Some "string");
            (22, Some "string");
            (23, Some "string");
            (24, Some "string");
            (25, Some "string");
            (26, Some "string");
            (27, Some "string");
            (28, Some "string");
            (29, Some "string");
            (30, Some "string");
            (31, Some "string");
            (32, Some "string");
            (33, Some "string");
            (34, Some "operator");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  content: \"a #{$size} b\"",
          [
            (1, None);
            (2, None);
            (9, Some "property");
            (10, Some "operator");
            (11, None);
            (12, Some "string");
            (13, Some "string");
            (14, Some "string");
            (16, Some "operator");
            (21, Some "variable-2");
            (22, Some "operator");
            (23, Some "string");
            (25, Some "string");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ("", [], [ 0; 0; 0; 0; 0; 0 ]);
        ( "  // line comment",
          [ (1, None); (2, None); (17, Some "comment") ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ("    still in comment", [ (20, Some "comment") ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "  /* block comment",
          [ (1, None); (2, None); (18, Some "comment") ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "    ends here */ color: red",
          [
            (16, Some "comment");
            (17, None);
            (22, Some "property");
            (23, Some "operator");
            (24, None);
            (27, Some "keyword");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  property: TRUE and false or null not auto !important",
          [
            (1, None);
            (2, None);
            (10, Some "tag");
            (11, Some "operator");
            (12, None);
            (16, Some "tag");
            (17, None);
            (20, Some "operator");
            (21, None);
            (26, Some "keyword");
            (27, None);
            (29, Some "operator");
            (30, None);
            (34, Some "keyword");
            (35, None);
            (38, Some "operator");
            (39, None);
            (43, Some "keyword");
            (44, None);
            (54, Some "keyword");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  property: neutral ! bang",
          [
            (1, None);
            (2, None);
            (10, Some "tag");
            (11, Some "operator");
            (12, None);
            (19, Some "tag");
            (20, None);
            (21, Some "operator");
            (22, None);
            (26, Some "tag");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ("=mixin-def", [ (10, Some "meta") ], [ 3; 3; 3; 3; 3; 3 ]);
        ("+mixin-call", [ (11, Some "meta") ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "@extend %placeholder",
          [ (8, Some "def"); (9, Some "operator"); (20, Some "tag") ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ("@extend name", [ (12, Some "def") ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "@function calculate($x)",
          [
            (9, Some "def");
            (10, None);
            (19, Some "tag");
            (20, Some "operator");
            (22, Some "variable-2");
            (23, Some "operator");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "  @if $x == 1",
          [
            (1, None);
            (2, None);
            (5, Some "def");
            (6, None);
            (8, Some "variable-2");
            (9, None);
            (10, Some "operator");
            (11, Some "operator");
            (12, None);
            (13, Some "number");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "    @return 10px",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (11, Some "def");
            (12, None);
            (14, Some "number");
            (16, Some "unit");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  @else if false",
          [
            (1, None);
            (2, None);
            (10, Some "def");
            (11, None);
            (16, Some "keyword");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "    @each $j in list",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (9, Some "def");
            (10, None);
            (12, Some "variable-2");
            (13, None);
            (15, Some "unit");
            (16, None);
            (20, Some "tag");
          ],
          [ 6; 6; 6; 6; 6; 6 ] );
        ( "      @for $i from 1 to 4",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (10, Some "def");
            (11, None);
            (13, Some "variable-2");
            (14, None);
            (18, Some "tag");
            (19, None);
            (20, Some "number");
            (21, None);
            (23, Some "tag");
            (24, None);
            (25, Some "number");
          ],
          [ 9; 9; 9; 9; 9; 9 ] );
        ( "        @while $i > 3",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (7, None);
            (8, None);
            (14, Some "def");
            (15, None);
            (17, Some "variable-2");
            (18, None);
            (19, Some "operator");
            (20, None);
            (21, Some "number");
          ],
          [ 9; 9; 9; 9; 9; 9 ] );
        ( "          $i: $i - 1",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (7, None);
            (8, None);
            (9, None);
            (10, None);
            (12, Some "variable-2");
            (13, Some "operator");
            (14, None);
            (16, Some "variable-2");
            (17, None);
            (18, Some "operator");
            (19, None);
            (20, Some "number");
          ],
          [ 9; 9; 9; 9; 9; 9 ] );
        ( "  @media screen",
          [ (1, None); (2, None); (8, Some "def"); (9, None); (15, Some "tag") ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "    .hello, #world, .#{$var}:hover",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (10, Some "qualifier");
            (11, None);
            (12, None);
            (18, Some "builtin");
            (19, None);
            (20, None);
            (21, Some "tag");
            (23, Some "operator");
            (27, Some "variable-2");
            (28, Some "operator");
            (34, Some "type");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "      -webkit-transform: rotate(90deg)",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (14, Some "meta");
            (23, Some "property");
            (24, Some "operator");
            (25, None);
            (31, Some "atom");
            (32, Some "operator");
            (34, Some "number");
            (37, Some "tag");
            (38, Some "operator");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "      content: \"escaped \\\\\"",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (13, Some "property");
            (14, Some "operator");
            (15, None);
            (16, Some "string");
            (17, Some "string");
            (18, Some "string");
            (19, Some "string");
            (20, Some "string");
            (21, Some "string");
            (22, Some "string");
            (23, Some "string");
            (24, Some "string");
            (25, Some "string");
            (26, Some "string");
            (27, Some "string");
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ( "      content: \"\\\"🌍 #{$name} rest\"",
          [
            (1, Some "string");
            (2, Some "string");
            (3, Some "string");
            (4, Some "string");
            (5, Some "string");
            (6, Some "string");
            (7, Some "string");
            (8, Some "string");
            (9, Some "string");
            (10, Some "string");
            (11, Some "string");
            (12, Some "string");
            (13, Some "string");
            (14, Some "string");
            (16, Some "string");
            (17, None);
            (18, Some "string");
            (19, Some "string");
            (20, Some "string");
            (21, Some "string");
            (23, Some "operator");
            (28, Some "variable-2");
            (29, Some "operator");
            (30, Some "string");
            (31, Some "string");
            (32, Some "string");
            (33, Some "string");
            (35, Some "string");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "      color: color black linear-gradient",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (11, Some "property");
            (12, Some "operator");
            (13, None);
            (18, Some "atom");
            (19, None);
            (24, Some "keyword");
            (25, None);
            (40, Some "atom");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "      letter-spacing: 3em",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (20, Some "property");
            (21, Some "operator");
            (22, None);
            (23, Some "number");
            (25, Some "unit");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "      width: url(\"a b\")",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (11, Some "property");
            (12, Some "operator");
            (13, None);
            (16, Some "atom");
            (17, Some "operator");
            (18, Some "string");
            (19, Some "string");
            (20, Some "string");
            (22, Some "string");
            (23, Some "operator");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "      width: url(  abc) ",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (11, Some "property");
            (12, Some "operator");
            (13, None);
            (16, Some "atom");
            (19, Some "operator");
            (19, Some "string");
            (20, Some "string");
            (21, Some "string");
            (22, Some "string");
            (23, Some "operator");
            (24, None);
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "      other: url unknown",
          [
            (1, None);
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (11, Some "tag");
            (12, Some "operator");
            (13, None);
            (17, None);
            (24, Some "tag");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        (":before", [ (7, Some "type") ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "  : color",
          [
            (1, None);
            (2, None);
            (3, Some "operator");
            (4, None);
            (9, Some "atom");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  # $ . : : :: -> @ :=",
          [
            (1, None);
            (2, None);
            (4, None);
            (5, Some "variable-2");
            (6, None);
            (8, None);
            (9, Some "operator");
            (10, None);
            (11, Some "operator");
            (12, None);
            (13, Some "operator");
            (14, Some "operator");
            (15, None);
            (16, Some "operator");
            (17, Some "operator");
            (18, None);
            (19, None);
            (20, None);
            (21, Some "operator");
            (22, Some "operator");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  color: ??? 🌍",
          [
            (1, None);
            (2, None);
            (7, Some "property");
            (8, Some "operator");
            (9, None);
            (10, None);
            (11, None);
            (12, None);
            (13, None);
            (14, None);
            (15, None);
          ],
          [ 3; 3; 3; 3; 3; 3 ] );
        ("p", [ (1, Some "tag") ], [ 0; 0; 0; 0; 0; 0 ]);
        ( "  color: red",
          [
            (1, None);
            (2, None);
            (7, Some "property");
            (8, Some "operator");
            (9, None);
            (12, Some "keyword");
          ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ( "  @return",
          [ (1, None); (2, None); (9, Some "def") ],
          [ 0; 0; 0; 0; 0; 0 ] );
        ("}", [ (1, Some "operator") ], [ 0; 0; 0; 0; 0; 0 ]);
      ] );
  ]
