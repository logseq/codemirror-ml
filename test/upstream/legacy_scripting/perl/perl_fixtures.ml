(* Captured from the pinned Perl tokenizer using CodeMirror StringStream.
   Each pair is an exclusive UTF-16 end offset and style. Empty style denotes null. *)
let cases =
  [
    ( "keywords and names",
      [
        ( "package Thing; use strict;",
          [
            (7, "keyword");
            (8, "");
            (13, "meta");
            (14, "");
            (15, "");
            (18, "keyword");
            (19, "");
            (25, "meta");
            (26, "");
          ] );
        ( "sub hello { say STDOUT; return 1; }",
          [
            (3, "keyword");
            (4, "");
            (9, "meta");
            (10, "");
            (11, "");
            (12, "");
            (15, "keyword");
            (16, "");
            (22, "builtin");
            (23, "");
            (24, "");
            (30, "keyword");
            (31, "");
            (32, "number");
            (33, "");
            (34, "");
            (35, "");
          ] );
        ( "if else elsif while unless for foreach BEGIN END PRINT READLINE iffy",
          [
            (2, "keyword");
            (3, "");
            (7, "keyword");
            (8, "");
            (13, "keyword");
            (14, "");
            (19, "keyword");
            (20, "");
            (26, "keyword");
            (27, "");
            (30, "keyword");
            (31, "");
            (38, "keyword");
            (39, "");
            (44, "builtin");
            (45, "");
            (48, "builtin");
            (49, "");
            (54, "builtin");
            (55, "");
            (63, "builtin");
            (64, "");
            (68, "meta");
          ] );
        ( "FOO_ FOO1 FOOa :BEGIN :say Foo::print; TRUE undef die quotemeta",
          [
            (4, "meta");
            (5, "");
            (9, "meta");
            (10, "");
            (14, "meta");
            (15, "");
            (16, "operator");
            (21, "meta");
            (22, "");
            (23, "operator");
            (26, "meta");
            (27, "");
            (30, "meta");
            (32, "operator");
            (37, "meta");
            (38, "");
            (39, "");
            (43, "meta");
            (44, "");
            (49, "keyword");
            (50, "");
            (53, "keyword");
            (54, "");
            (63, "meta");
          ] );
        ( "constructor toString hasOwnProperty __proto__",
          [
            (11, "meta");
            (12, "");
            (20, "meta");
            (21, "");
            (35, "meta");
            (36, "");
            (45, "meta");
          ] );
        ( "A_B_cd AB_1cd A_9 z",
          [
            (6, "meta");
            (7, "");
            (13, "meta");
            (14, "");
            (17, "meta");
            (18, "");
            (19, "meta");
          ] );
      ] );
    ( "operator runs",
      [
        ( "x not and or xor lt gt le ge eq ne cmp",
          [
            (1, "operator");
            (2, "");
            (5, "operator");
            (6, "");
            (9, "operator");
            (10, "");
            (12, "operator");
            (13, "");
            (16, "operator");
            (17, "");
            (19, "operator");
            (20, "");
            (22, "operator");
            (23, "");
            (25, "operator");
            (26, "");
            (28, "operator");
            (29, "");
            (31, "operator");
            (32, "");
            (34, "operator");
            (35, "");
            (38, "operator");
          ] );
        ( "-> ++ -- ** =~ !~ + - . .. ... << >> <= >= <=> ~~ && || // => ::",
          [
            (2, "operator");
            (3, "");
            (5, "operator");
            (6, "");
            (8, "operator");
            (9, "");
            (11, "operator");
            (12, "");
            (14, "operator");
            (15, "");
            (17, "operator");
            (18, "");
            (19, "operator");
            (20, "");
            (21, "operator");
            (22, "");
            (23, "operator");
            (24, "");
            (26, "operator");
            (27, "");
            (30, "operator");
            (31, "");
            (33, "operator");
            (34, "");
            (36, "operator");
            (37, "");
            (39, "operator");
            (40, "");
            (42, "operator");
            (43, "");
            (46, "operator");
            (47, "");
            (49, "operator");
            (50, "");
            (52, "operator");
            (53, "");
            (55, "operator");
            (56, "");
            (57, "operator");
            (58, "operator");
            (59, "");
            (61, "operator");
            (62, "");
            (64, "operator");
          ] );
        ( "+= -= *= %= <=>== ^ & | , ? : ! ~ ; % * /= /tail",
          [
            (2, "operator");
            (3, "");
            (5, "operator");
            (6, "");
            (8, "operator");
            (9, "");
            (10, "");
            (11, "operator");
            (12, "");
            (13, "");
            (14, "");
            (15, "");
            (17, "operator");
            (18, "");
            (19, "operator");
            (20, "");
            (21, "operator");
            (22, "");
            (23, "operator");
            (24, "");
            (25, "");
            (26, "");
            (27, "operator");
            (28, "");
            (29, "operator");
            (30, "");
            (31, "");
            (32, "");
            (33, "");
            (34, "");
            (35, "");
            (36, "");
            (37, "operator");
            (38, "");
            (39, "operator");
            (40, "");
            (41, "operator");
            (42, "operator");
            (43, "");
            (44, "operator");
            (48, "meta");
          ] );
        ("# comment", [ (9, "comment") ]);
        ("$# comment", [ (2, "builtin"); (3, ""); (10, "meta") ]);
      ] );
    ( "sigils and bare hash keys",
      [
        ( "my ($foo, @items, %ENV, $a, $_, @_, $ARGV);",
          [
            (2, "def");
            (3, "");
            (4, "");
            (8, "variable");
            (9, "");
            (10, "");
            (16, "variable");
            (17, "");
            (18, "");
            (22, "builtin");
            (23, "");
            (24, "");
            (26, "builtin");
            (27, "");
            (28, "");
            (30, "builtin");
            (31, "");
            (32, "");
            (34, "builtin");
            (35, "");
            (36, "");
            (41, "builtin");
            (42, "");
            (43, "");
          ] );
        ( "$1 ${42} $1foo $^W $^Z $# $$ $/ %! @+ @- $@",
          [
            (2, "builtin");
            (3, "");
            (8, "builtin");
            (9, "");
            (11, "builtin");
            (14, "meta");
            (15, "");
            (18, "builtin");
            (19, "");
            (21, "operator");
            (22, "meta");
            (23, "");
            (25, "builtin");
            (26, "");
            (28, "builtin");
            (29, "");
            (31, "builtin");
            (32, "");
            (34, "builtin");
            (35, "");
            (37, "builtin");
            (38, "");
            (40, "builtin");
            (41, "");
            (43, "builtin");
          ] );
        ( "${foo} @{bar} %{env} &$foo &$ ${12z} ${missing ${}",
          [
            (6, "variable");
            (7, "");
            (13, "variable");
            (14, "");
            (20, "variable");
            (21, "");
            (26, "variable");
            (27, "");
            (29, "variable");
            (30, "");
            (36, "variable");
            (37, "");
            (46, "");
            (47, "");
            (49, "");
            (50, "");
          ] );
        ( "{foo} {x} {abc1} {if} { foo } {0} {+x} $hash{else}",
          [
            (1, "");
            (4, "string");
            (5, "");
            (6, "");
            (7, "");
            (8, "string");
            (9, "");
            (10, "");
            (11, "");
            (15, "string");
            (16, "");
            (17, "");
            (18, "");
            (20, "string");
            (21, "");
            (22, "");
            (23, "");
            (24, "");
            (27, "meta");
            (28, "");
            (29, "");
            (30, "");
            (31, "");
            (32, "number");
            (33, "");
            (34, "");
            (35, "");
            (36, "operator");
            (37, "operator");
            (38, "");
            (39, "");
            (44, "variable");
            (45, "");
            (49, "string");
            (50, "");
          ] );
      ] );
    ( "numbers",
      [
        ( "0 123 12_3 -12 12e+3 12e-3 12e 12E3 1_2e4",
          [
            (1, "number");
            (2, "");
            (5, "number");
            (6, "");
            (10, "number");
            (11, "");
            (12, "operator");
            (14, "number");
            (15, "");
            (20, "number");
            (21, "");
            (26, "number");
            (27, "");
            (29, "number");
            (30, "meta");
            (31, "");
            (33, "number");
            (35, "meta");
            (36, "");
            (41, "number");
          ] );
        ( ".25 -0.5 -.7 -1_2.4e-3 1. 2.e4 1_.2 1_. 1..2 1.2e+ 1.2e3",
          [
            (3, "number");
            (4, "");
            (8, "number");
            (9, "");
            (12, "number");
            (13, "");
            (22, "number");
            (23, "");
            (25, "number");
            (26, "");
            (28, "number");
            (30, "meta");
            (31, "");
            (35, "number");
            (36, "");
            (38, "number");
            (39, "operator");
            (40, "");
            (42, "number");
            (44, "number");
            (45, "");
            (48, "number");
            (49, "meta");
            (50, "operator");
            (51, "");
            (56, "number");
          ] );
        ( "0xDEAD_beef 0b10_1 0X10 0b2 0x 0b_ 0x_ -0xA -2e4",
          [
            (11, "number");
            (12, "");
            (18, "number");
            (19, "");
            (20, "number");
            (23, "meta");
            (24, "");
            (25, "number");
            (27, "meta");
            (28, "");
            (29, "number");
            (30, "operator");
            (31, "");
            (34, "number");
            (35, "");
            (38, "number");
            (39, "");
            (40, "operator");
            (43, "number");
            (44, "");
            (45, "operator");
            (48, "number");
          ] );
      ] );
    ( "plain and multiline quotes",
      [
        ( "'a\\'b' \"c\\\\\" + `cmd`",
          [
            (6, "string");
            (7, "");
            (12, "string");
            (13, "");
            (14, "operator");
            (15, "");
            (20, "builtin");
          ] );
        ("\"line\\", [ (6, "string") ]);
        ("", []);
        ("\"; print", [ (1, "string"); (2, ""); (3, ""); (8, "keyword") ]);
        ( "'😀x' é😀_foo # café",
          [
            (5, "string");
            (6, "");
            (7, "");
            (8, "");
            (9, "");
            (13, "meta");
            (14, "");
            (20, "comment");
          ] );
      ] );
    ( "quote variants and closers",
      [
        ( "q(foo) qq[bar] qw{a b} qr<b>gim qx!date!s q^car^",
          [
            (6, "string");
            (7, "");
            (14, "string");
            (15, "");
            (22, "bracket");
            (23, "");
            (31, "string.special");
            (32, "");
            (41, "string.special");
            (42, "");
            (48, "string");
          ] );
        ( "q'a' qq\"a\" qw/a/ qr~a~g qx[a]gmx",
          [
            (4, "string");
            (5, "");
            (10, "string");
            (11, "");
            (16, "bracket");
            (17, "");
            (23, "string.special");
            (24, "");
            (32, "string.special");
          ] );
        ( "q(a(b)c) q{x\\}y} q<one> qq(two)",
          [
            (6, "string");
            (7, "meta");
            (8, "");
            (9, "");
            (16, "string");
            (17, "");
            (23, "string");
            (24, "");
            (31, "string");
          ] );
        ("qw[", [ (3, "bracket") ]);
        ("continued] q(", [ (10, "bracket"); (11, ""); (13, "string") ]);
        (") qx/", [ (1, "string"); (2, ""); (5, "string.special") ]);
        ("done/g", [ (6, "string.special") ]);
      ] );
    ( "match and substitutions",
      [
        ( "m(a)g m[ab]o m{a\\}b}x m<ab>p m!ok!l m^x^u",
          [
            (5, "string.special");
            (6, "");
            (12, "string.special");
            (13, "");
            (21, "string.special");
            (22, "");
            (28, "string.special");
            (29, "");
            (35, "string.special");
            (36, "");
            (41, "string.special");
          ] );
        ( "$x =~ /abc\\/x/g; $x !~\t /def/s; $x / a",
          [
            (2, "variable");
            (3, "");
            (5, "operator");
            (6, "");
            (15, "string.special");
            (16, "");
            (17, "");
            (19, "variable");
            (20, "");
            (22, "operator");
            (24, "");
            (30, "string.special");
            (31, "");
            (32, "");
            (34, "variable");
            (35, "");
            (36, "operator");
            (37, "");
            (38, "meta");
          ] );
        ( "s/foo/bar/g y[a][b]d tr{l}{u}x trr",
          [
            (6, "string.special");
            (11, "string.special");
            (12, "");
            (16, "string.special");
            (20, "string.special");
            (21, "");
            (26, "string.special");
            (30, "string.special");
            (31, "");
            (34, "meta");
          ] );
        ( "s{one}   {two}i s!f!b!p tr(x)(y)a",
          [
            (6, "string.special");
            (9, "");
            (15, "string.special");
            (16, "");
            (20, "string.special");
            (23, "string.special");
            (24, "");
            (29, "string.special");
            (33, "string.special");
          ] );
        ("  s/a/", [ (2, ""); (6, "string.special") ]);
        ("", []);
        ( "  b/g; print",
          [ (2, ""); (5, "string.special"); (6, ""); (7, ""); (12, "keyword") ]
        );
        ("s/one", [ (5, "string.special") ]);
        ("continued/two/m", [ (10, "string.special"); (15, "string.special") ]);
      ] );
    ( "unquoted heredoc",
      [
        ( "print <<EOF; # opening line",
          [ (5, "keyword"); (6, ""); (27, "string") ] );
        ("body 😀", [ (7, "string") ]);
        (" EOF", [ (4, "string") ]);
        ("EOF ", [ (4, "string") ]);
        ("", []);
        ("EOF", [ (3, "string") ]);
        ("say $value;", [ (3, "keyword"); (4, ""); (10, "variable"); (11, "") ]);
      ] );
    ( "quoted heredoc and POD",
      [
        ( "print <<'TAG';",
          [ (5, "keyword"); (6, ""); (8, "operator"); (14, "string") ] );
        ("one", [ (3, "string") ]);
        ("TAG", [ (3, "string") ]);
        ( "print <<\"TWO\";",
          [ (5, "keyword"); (6, ""); (8, "operator"); (14, "string") ] );
        ("two", [ (3, "string") ]);
        ("TWO", [ (3, "string") ]);
        ("=itemized", [ (1, "operator"); (9, "meta") ]);
        ("=item title", [ (11, "string") ]);
        ("body", [ (4, "string") ]);
        ("=cut ", [ (5, "string") ]);
        ("=cut", [ (4, "string") ]);
        ("if $ok", [ (2, "keyword"); (3, ""); (6, "variable") ]);
      ] );
    ( "sentinel comment",
      [
        ("__END__ trailing", [ (16, "comment") ]);
        ("everything", [ (10, "comment") ]);
        ("end\000say", [ (4, "comment"); (7, "keyword") ]);
      ] );
    ( "sentinel builtin",
      [
        ("__DATA__", [ (8, "builtin") ]);
        ("data", [ (4, "builtin") ]);
        ("\000 my", [ (1, "builtin"); (2, ""); (4, "def") ]);
      ] );
    ( "sentinel C string",
      [
        ("__C__ trailing", [ (5, "meta"); (6, ""); (14, "meta") ]);
        ("__C__", [ (5, "string") ]);
        ("code\000 print", [ (5, "string"); (6, ""); (11, "keyword") ]);
      ] );
    ( "incomplete quotes and repeated delimiter",
      [
        ("foo:q{a}", [ (3, "meta"); (4, "operator"); (8, "string") ]);
        ( "qqx qxabc qw_",
          [ (3, "meta"); (4, ""); (9, "meta"); (10, ""); (13, "meta") ] );
        ("<<'unterminated", [ (2, "operator"); (15, "string") ]);
        ( "still' + 1",
          [ (6, "string"); (7, ""); (8, "operator"); (9, ""); (10, "number") ]
        );
        ("m(", [ (2, "string.special") ]);
        (") m^", [ (1, "string.special"); (2, ""); (4, "string.special") ]);
        ("^", [ (1, "string.special") ]);
        ("s[", [ (2, "string.special") ]);
        ("]", [ (1, "string.special") ]);
        (" ]p", [ (1, ""); (3, "string.special") ]);
      ] );
  ]
