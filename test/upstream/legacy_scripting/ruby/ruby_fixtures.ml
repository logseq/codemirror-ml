(* Raw token endpoints and indents from the pinned Ruby mode and StringStream. *)
let indent_probes =
  [
    "x";
    "end";
    "endless";
    "}";
    "]";
    ")";
    "until";
    "else";
    "elsif";
    "when";
    "rescue";
    "";
  ]

let cases =
  [
    ( "lexical classes",
      [
        ( "alias BEGIN end self nil __dir__ defined? Def class Person",
          [
            (5, Some "keyword");
            (6, None);
            (11, Some "keyword");
            (12, None);
            (15, Some "keyword");
            (16, None);
            (20, Some "keyword");
            (21, None);
            (24, Some "keyword");
            (25, None);
            (32, Some "keyword");
            (33, None);
            (41, Some "keyword");
            (42, None);
            (45, Some "tag");
            (46, None);
            (51, Some "keyword");
            (52, None);
            (58, Some "tag");
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "def answer?; obj.end Foo: foo!: :$x :@x :日本 :1 :<= :<< :+ :- :/ :* \
           :| :& :! ::",
          [
            (3, Some "keyword");
            (4, None);
            (11, Some "def");
            (12, None);
            (13, None);
            (16, Some "variable");
            (17, Some "operator");
            (20, Some "property");
            (21, None);
            (25, Some "atom");
            (26, None);
            (31, Some "atom");
            (32, None);
            (35, Some "atom");
            (36, None);
            (39, Some "atom");
            (40, None);
            (43, Some "atom");
            (44, None);
            (45, Some "operator");
            (46, Some "number");
            (47, None);
            (49, Some "atom");
            (50, Some "operator");
            (51, None);
            (54, Some "atom");
            (55, None);
            (57, Some "atom");
            (58, None);
            (60, Some "atom");
            (61, None);
            (63, Some "atom");
            (64, None);
            (66, Some "atom");
            (67, None);
            (69, Some "atom");
            (70, None);
            (72, Some "atom");
            (73, None);
            (75, Some "atom");
            (76, None);
            (78, Some "atom");
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "local @name @@field $abc $12 $123 $! $é @😀 ١foo  ok const! method? 𐐷",
          [
            (5, Some "variable");
            (6, None);
            (11, Some "propertyName");
            (12, None);
            (19, Some "propertyName");
            (20, None);
            (24, Some "variableName.special");
            (25, None);
            (28, Some "variableName.special");
            (29, None);
            (32, Some "variableName.special");
            (33, Some "number");
            (34, None);
            (36, Some "variableName.special");
            (37, None);
            (39, Some "variableName.special");
            (40, None);
            (43, Some "propertyName");
            (44, None);
            (48, Some "variable");
            (50, None);
            (52, Some "variable");
            (53, None);
            (59, Some "variable");
            (60, None);
            (67, Some "variable");
            (68, None);
            (70, Some "variable");
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "?! ?\\M-\\C-x ?\\n ?😀 @ @1 @@@ 0 08 0xFaZ 0b102 0.123 0.foo 0. 0.E-12",
          [
            (2, Some "string");
            (3, None);
            (11, Some "string");
            (12, None);
            (15, Some "string");
            (16, None);
            (18, Some "string");
            (19, Some "variable");
            (20, None);
            (21, None);
            (22, None);
            (23, None);
            (24, Some "number");
            (25, None);
            (26, None);
            (27, None);
            (28, None);
            (29, None);
            (30, Some "number");
            (31, None);
            (32, Some "number");
            (33, Some "number");
            (34, None);
            (38, Some "number");
            (39, Some "tag");
            (40, None);
            (44, Some "number");
            (45, Some "number");
            (46, None);
            (49, Some "number");
            (51, Some "number");
            (52, None);
            (55, Some "number");
            (57, Some "variable");
            (58, None);
            (61, Some "number");
            (64, Some "number");
            (65, Some "operator");
            (67, Some "number");
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "1_2 1.23e-45 1.e2 2e+x 1..2 7__ 8e__ 30.1_ 5E+1 -> +.^ ! & * %% %x= \
           %abc",
          [
            (3, Some "number");
            (4, None);
            (12, Some "number");
            (13, None);
            (14, Some "number");
            (15, Some "operator");
            (17, Some "property");
            (18, None);
            (19, Some "number");
            (20, Some "variable");
            (21, Some "operator");
            (22, Some "variable");
            (23, None);
            (24, Some "number");
            (26, Some "operator");
            (27, Some "number");
            (28, None);
            (31, Some "number");
            (32, None);
            (36, Some "number");
            (37, None);
            (42, Some "number");
            (43, None);
            (47, Some "number");
            (48, None);
            (50, Some "operator");
            (51, None);
            (54, Some "operator");
            (55, None);
            (56, None);
            (57, None);
            (58, None);
            (59, None);
            (60, Some "operator");
            (61, None);
            (65, Some "string");
            (66, Some "variable");
            (67, Some "operator");
            (68, None);
            (69, Some "operator");
            (72, Some "variable");
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
      ] );
    ( "block comments",
      [
        ("=begin", [ (6, Some "comment") ], (None, []));
        ("middle # x", [ (10, Some "comment") ], (None, []));
        ("", [], (None, []));
        (" =end", [ (5, Some "comment") ], (None, []));
        ("=end continued", [ (14, Some "comment") ], (None, []));
        ("true", [ (4, Some "comment") ], (None, []));
        ("=end", [ (4, Some "comment") ], (Some 0, []));
        ("next", [ (4, Some "keyword") ], (Some 0, []));
        ("=beginx", [ (7, Some "variable") ], (Some 0, []));
        ("=begin ", [ (7, None) ], (Some 0, []));
        ("# only a line", [ (13, Some "comment") ], (Some 0, []));
        ("name", [ (4, Some "variable") ], (Some 0, []));
      ] );
    ( "quotes and interpolation",
      [
        ( "'a\\'b' \"escaped \\#{bar} #{b({c: 2})} #@var #$g\" obj.",
          [
            (6, Some "string");
            (7, None);
            (26, Some "string");
            (27, Some "variable");
            (28, None);
            (29, None);
            (31, Some "atom");
            (32, None);
            (33, Some "number");
            (34, None);
            (35, None);
            (38, Some "string");
            (42, Some "propertyName");
            (44, Some "string");
            (46, Some "variableName.special");
            (47, Some "string");
            (48, None);
            (51, Some "variable");
            (52, Some "operator");
          ],
          (Some 2, []) );
        ( "\"multi #{x",
          [ (9, Some "string"); (10, Some "variable") ],
          (None, []) );
        ( "{ y: \"z\" } } done",
          [
            (1, None);
            (2, None);
            (4, Some "atom");
            (5, None);
            (8, Some "string");
            (9, None);
            (10, None);
            (11, None);
            (17, Some "string");
          ],
          (None, []) );
        ( "end\" :'atom' :\"#{foo}x\" `echo #$x`",
          [
            (4, Some "string");
            (5, None);
            (12, Some "atom");
            (13, None);
            (17, Some "atom");
            (20, Some "variable");
            (23, Some "atom");
            (24, None);
            (31, Some "string");
            (33, Some "variableName.special");
            (34, Some "string");
          ],
          (Some 0, []) );
        ( "%W(a #{b} c) %Q[a #{d} c] %w(a #{b}) %x(a #{b}) %q(a #{b}) %s(a \
           #{b}) %r(a #{b})",
          [
            (7, Some "string");
            (8, Some "variable");
            (12, Some "string");
            (13, None);
            (20, Some "string");
            (21, Some "variable");
            (25, Some "string");
            (26, None);
            (36, Some "string");
            (37, None);
            (47, Some "string");
            (48, None);
            (58, Some "string");
            (59, None);
            (66, Some "atom");
            (67, Some "variable");
            (69, Some "atom");
            (70, None);
            (77, Some "string.special");
            (78, Some "variable");
            (80, Some "string.special");
          ],
          (Some 0, []) );
        ( "%{a #{b} c} %{#{{k: 0}}} %q{x\\}y} %Q#foo# %w hi",
          [
            (6, Some "string");
            (7, Some "variable");
            (11, Some "string");
            (12, None);
            (16, Some "string");
            (17, None);
            (19, Some "atom");
            (20, None);
            (21, Some "number");
            (22, None);
            (24, Some "string");
            (25, None);
            (31, Some "string");
            (32, Some "variable");
            (33, None);
            (34, None);
            (41, Some "string");
            (42, None);
            (44, Some "operator");
            (45, None);
            (47, Some "variable");
          ],
          (Some 0, []) );
        ( "x = \"literal #@",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (14, Some "string");
            (15, None);
          ],
          (None, []) );
        ( "@x#@x\"",
          [ (3, Some "string"); (5, Some "propertyName"); (6, Some "string") ],
          (Some 0, []) );
        ("next", [ (4, Some "keyword") ], (Some 0, []));
      ] );
    ( "regex lookahead",
      [
        ( "/abc\\\\/d/ /([a/b])/ /[x}]/ x / y / z",
          [
            (7, Some "string.special");
            (8, Some "variable");
            (11, Some "string.special");
            (12, None);
            (13, None);
            (14, Some "variable");
            (15, Some "operator");
            (16, Some "variable");
            (17, None);
            (18, None);
            (21, Some "string.special");
            (22, None);
            (23, Some "variable");
            (24, None);
            (25, None);
            (30, Some "string.special");
            (31, None);
            (32, Some "variable");
            (33, None);
            (34, Some "operator");
            (35, None);
            (36, Some "variable");
          ],
          (Some 0, []) );
        ( "/[(]/ /foo)]/ /a\\\\/ /a\\\\\\\\/x / / ",
          [
            (1, Some "operator");
            (2, None);
            (3, None);
            (4, None);
            (7, Some "string.special");
            (10, Some "variable");
            (11, None);
            (12, None);
            (15, Some "string.special");
            (16, Some "variable");
            (17, None);
            (18, None);
            (21, Some "string.special");
            (22, Some "variable");
            (23, None);
            (24, None);
            (25, None);
            (26, None);
            (30, Some "string.special");
            (31, None);
            (32, Some "operator");
            (33, None);
          ],
          (Some 0, []) );
        ( "a/=b c/ d",
          [
            (1, Some "variable");
            (7, Some "string.special");
            (8, None);
            (9, Some "variable");
          ],
          (Some 0, []) );
        ( "x / (y / z",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (5, None);
            (6, Some "variable");
            (7, None);
            (8, Some "operator");
            (9, None);
            (10, Some "variable");
          ],
          (Some 2, [ (")", Some 0) ]) );
        ( "/ /a/b/",
          [
            (3, Some "string.special");
            (4, Some "variable");
            (7, Some "string.special");
          ],
          (Some 2, [ (")", Some 0) ]) );
        ( "/([a]/#{x} #@v)/i",
          [ (6, Some "string.special"); (17, Some "comment") ],
          (Some 2, [ (")", Some 0) ]) );
      ] );
    ( "heredocs",
      [
        ( "x = <<-'TXT'; # comment",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (23, Some "string");
          ],
          (None, []) );
        ("  hello #{name}", [ (15, Some "string") ], (None, []));
        ("", [], (None, []));
        ( " \tTXTtail",
          [ (5, Some "string"); (9, Some "variable") ],
          (Some 0, []) );
        ("finish", [ (6, Some "variable") ], (Some 0, []));
        ( "x = <<~`_END`",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (13, Some "string");
          ],
          (None, []) );
        ("  _EN", [ (5, Some "string") ], (None, []));
        ("\t_END", [ (5, Some "string") ], (Some 0, []));
        ( "x=<<-?case;",
          [
            (1, Some "variable");
            (5, Some "operator");
            (7, Some "string");
            (10, Some "variable");
            (11, None);
          ],
          (Some 0, []) );
        ( " ?case rest",
          [
            (1, None);
            (3, Some "string");
            (6, Some "variable");
            (7, None);
            (11, Some "variable");
          ],
          (Some 0, []) );
        ( "x = <<-BAD trailing",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (7, Some "operator");
            (10, Some "tag");
            (11, None);
            (19, Some "variable");
          ],
          (Some 0, []) );
        ( "x = <<-\"ONE';",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (13, Some "string");
          ],
          (None, []) );
        ("  ONE", [ (5, Some "string") ], (Some 0, []));
        ( "a <<-ÑAME",
          [
            (1, Some "variable");
            (2, None);
            (5, Some "operator");
            (9, Some "variable");
          ],
          (Some 0, []) );
      ] );
    ( "indentation contexts",
      [
        ( "def lower",
          [ (3, Some "keyword"); (4, None); (9, Some "def") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "\tclass Widget",
          [ (1, None); (6, Some "keyword"); (7, None); (13, Some "tag") ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "    case value",
          [ (4, None); (8, Some "keyword"); (9, None); (14, Some "variable") ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "      when 1",
          [ (6, None); (10, Some "keyword"); (11, None); (12, Some "number") ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "      list = [",
          [
            (6, None);
            (10, Some "variable");
            (11, None);
            (12, Some "operator");
            (13, None);
            (14, None);
          ],
          (Some 8, [ ("]", Some 6) ]) );
        ( "       :foo,",
          [ (7, None); (11, Some "atom"); (12, None) ],
          (Some 8, [ ("]", Some 6) ]) );
        ( "      ]",
          [ (6, None); (7, None) ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "    rescue",
          [ (4, None); (10, Some "keyword") ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "    end",
          [ (4, None); (7, Some "keyword") ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "\tend",
          [ (1, None); (4, Some "keyword") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ("end", [ (3, Some "keyword") ], (Some 0, []));
        ( "if yes",
          [ (2, Some "keyword"); (3, None); (6, Some "variable") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "  puts x if again",
          [
            (2, None);
            (6, Some "variable");
            (7, None);
            (8, Some "variable");
            (9, None);
            (11, Some "keyword");
            (12, None);
            (17, Some "variable");
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "elsif no",
          [ (5, Some "keyword"); (6, None); (8, Some "variable") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "else",
          [ (4, Some "keyword") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ("end", [ (3, Some "keyword") ], (Some 0, []));
        ( "unless ok",
          [ (6, Some "keyword"); (7, None); (9, Some "variable") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ( "  call do |a, bb|",
          [
            (2, None);
            (6, Some "variable");
            (7, None);
            (9, Some "keyword");
            (10, None);
            (11, None);
            (12, Some "def");
            (13, None);
            (14, None);
            (16, Some "def");
            (17, None);
          ],
          ( Some 4,
            [
              ("end", Some 2);
              ("until", Some 2);
              ("else", Some 2);
              ("elsif", Some 2);
              ("when", Some 2);
              ("rescue", Some 2);
            ] ) );
        ( "    result \\",
          [ (4, None); (10, Some "variable"); (11, None); (12, None) ],
          ( Some 6,
            [
              ("end", Some 4);
              ("until", Some 4);
              ("else", Some 4);
              ("elsif", Some 4);
              ("when", Some 4);
              ("rescue", Some 4);
            ] ) );
        ( "  end ",
          [ (2, None); (5, Some "keyword"); (6, None) ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ("end", [ (3, Some "keyword") ], (Some 0, []));
        ( "until done",
          [ (5, Some "keyword"); (6, None); (10, Some "variable") ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ("end", [ (3, Some "keyword") ], (Some 0, []));
        ( "loop do |a|",
          [
            (4, Some "keyword");
            (5, None);
            (7, Some "keyword");
            (8, None);
            (9, None);
            (10, Some "def");
            (11, None);
          ],
          ( Some 2,
            [
              ("end", Some 0);
              ("until", Some 0);
              ("else", Some 0);
              ("elsif", Some 0);
              ("when", Some 0);
              ("rescue", Some 0);
            ] ) );
        ("end", [ (3, Some "keyword") ], (Some 0, []));
        ( "{|v| v}",
          [
            (1, None);
            (2, None);
            (3, Some "def");
            (4, None);
            (5, None);
            (6, Some "variable");
            (7, None);
          ],
          (Some 0, []) );
        ( "x = {",
          [
            (1, Some "variable");
            (2, None);
            (3, Some "operator");
            (4, None);
            (5, None);
          ],
          (Some 2, [ ("}", Some 0) ]) );
        (" ]", [ (1, None); (2, None) ], (Some 0, []));
        ( " foo +",
          [ (1, None); (4, Some "variable"); (5, None); (6, Some "operator") ],
          (Some 2, []) );
        ("", [], (Some 2, []));
        ("  continued", [ (2, None); (11, Some "variable") ], (Some 0, []));
        ("}", [ (1, None) ], (Some 0, []));
        ("end", [ (3, Some "keyword") ], (Some 0, []));
      ] );
    ( "indexed regex lookahead",
      [
        ( "/xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx \
           \\/ /a/ /",
          [
            (86, Some "string.special");
            (87, Some "variable");
            (90, Some "string.special");
          ],
          (Some 0, []) );
        ( "/((((((((((((((((/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x/x))))))))))))))))/",
          [
            (18, Some "string.special");
            (19, Some "variable");
            (22, Some "string.special");
            (23, Some "variable");
            (26, Some "string.special");
            (27, Some "variable");
            (30, Some "string.special");
            (31, Some "variable");
            (34, Some "string.special");
            (35, Some "variable");
            (38, Some "string.special");
            (39, Some "variable");
            (42, Some "string.special");
            (43, Some "variable");
            (46, Some "string.special");
            (47, Some "variable");
            (50, Some "string.special");
            (51, Some "variable");
            (54, Some "string.special");
            (55, Some "variable");
            (58, Some "string.special");
            (59, Some "variable");
            (62, Some "string.special");
            (63, Some "variable");
            (66, Some "string.special");
            (67, Some "variable");
            (70, Some "string.special");
            (71, Some "variable");
            (74, Some "string.special");
            (75, Some "variable");
            (78, Some "string.special");
            (79, Some "variable");
            (82, Some "string.special");
            (83, Some "variable");
            (86, Some "string.special");
            (87, Some "variable");
            (88, None);
            (89, None);
            (90, None);
            (91, None);
            (92, None);
            (93, None);
            (94, None);
            (95, None);
            (96, None);
            (97, None);
            (98, None);
            (99, None);
            (100, None);
            (101, None);
            (102, None);
            (103, None);
            (104, Some "operator");
          ],
          (Some 2, []) );
        ( "/xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx \
           \\[ /x/ \\] /",
          [
            (96, Some "string.special");
            (97, Some "variable");
            (103, Some "string.special");
          ],
          (Some 0, []) );
        ( "/xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx \
           [ /\\/ / ] \\\\/ y /q/",
          [
            (95, Some "string.special");
            (96, None);
            (99, Some "string.special");
            (100, None);
            (101, None);
            (102, None);
            (103, None);
            (104, None);
            (109, Some "string.special");
            (110, Some "variable");
            (111, Some "operator");
          ],
          (Some 2, []) );
        ( "/(((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((( \
           \\/x/ )/r/",
          [
            (1, Some "operator");
            (2, None);
            (3, None);
            (4, None);
            (5, None);
            (6, None);
            (7, None);
            (8, None);
            (9, None);
            (10, None);
            (11, None);
            (12, None);
            (13, None);
            (14, None);
            (15, None);
            (16, None);
            (17, None);
            (18, None);
            (19, None);
            (20, None);
            (21, None);
            (22, None);
            (23, None);
            (24, None);
            (25, None);
            (26, None);
            (27, None);
            (28, None);
            (29, None);
            (30, None);
            (31, None);
            (32, None);
            (33, None);
            (34, None);
            (35, None);
            (36, None);
            (37, None);
            (38, None);
            (39, None);
            (40, None);
            (41, None);
            (42, None);
            (43, None);
            (44, None);
            (45, None);
            (46, None);
            (47, None);
            (48, None);
            (49, None);
            (50, None);
            (51, None);
            (52, None);
            (53, None);
            (54, None);
            (55, None);
            (56, None);
            (57, None);
            (58, None);
            (59, None);
            (60, None);
            (61, None);
            (62, None);
            (63, None);
            (64, None);
            (65, None);
            (66, None);
            (67, None);
            (68, None);
            (69, None);
            (70, None);
            (71, None);
            (72, None);
            (73, None);
            (74, None);
            (75, None);
            (76, None);
            (77, None);
            (78, None);
            (79, None);
            (80, None);
            (81, None);
            (82, None);
            (83, None);
            (86, Some "string.special");
            (87, None);
            (88, None);
            (91, Some "string.special");
          ],
          (Some 2, [ (")", Some 0) ]) );
        ("end", [ (3, Some "keyword") ], (Some 2, [ (")", Some 0) ]));
      ] );
    ( "paused interpolation context",
      [
        ("%{#{", [ (4, Some "string") ], (None, []));
        ( "  do |x|",
          [
            (2, None);
            (4, Some "keyword");
            (5, None);
            (6, None);
            (7, Some "def");
            (8, None);
          ],
          (None, []) );
        ("  x", [ (2, None); (3, Some "variable") ], (None, []));
        ("} ok}", [ (5, Some "string") ], (Some 0, []));
        ("next", [ (4, Some "keyword") ], (Some 0, []));
      ] );
    ( "line controls",
      [
        ( " def x",
          [ (1, None); (4, Some "keyword"); (5, None); (6, Some "def") ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "  ﻿if ok",
          [ (3, None); (5, Some "keyword"); (6, None); (8, Some "variable") ],
          ( Some 5,
            [
              ("end", Some 3);
              ("until", Some 3);
              ("else", Some 3);
              ("elsif", Some 3);
              ("when", Some 3);
              ("rescue", Some 3);
            ] ) );
        ( "end",
          [ (3, Some "keyword") ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "=begin\r",
          [ (7, None) ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "\t¯value ok",
          [ (1, None); (10, Some "variable") ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "obj. # keep last token",
          [
            (3, Some "variable");
            (4, Some "operator");
            (5, None);
            (22, Some "comment");
          ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "end",
          [ (3, Some "property") ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "do",
          [ (2, Some "keyword") ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "|by|",
          [ (1, None); (3, Some "def"); (4, None) ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
        ( "elsewhere",
          [ (9, Some "variable") ],
          ( Some 3,
            [
              ("end", Some 1);
              ("until", Some 1);
              ("else", Some 1);
              ("elsif", Some 1);
              ("when", Some 1);
              ("rescue", Some 1);
            ] ) );
      ] );
  ]

let copied_interpolation = ([ (8, Some "string") ], [ (8, Some "string") ])

let keywords =
  [
    "alias";
    "and";
    "BEGIN";
    "begin";
    "break";
    "case";
    "class";
    "def";
    "defined?";
    "do";
    "else";
    "elsif";
    "END";
    "end";
    "ensure";
    "false";
    "for";
    "if";
    "in";
    "module";
    "next";
    "not";
    "or";
    "redo";
    "rescue";
    "retry";
    "return";
    "self";
    "super";
    "then";
    "true";
    "undef";
    "unless";
    "until";
    "when";
    "while";
    "yield";
    "nil";
    "raise";
    "throw";
    "catch";
    "fail";
    "loop";
    "callcc";
    "caller";
    "lambda";
    "proc";
    "public";
    "protected";
    "private";
    "require";
    "load";
    "require_relative";
    "extend";
    "autoload";
    "__END__";
    "__FILE__";
    "__LINE__";
    "__dir__";
  ]
