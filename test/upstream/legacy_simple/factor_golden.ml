(* Captured from Legacy Modes 6.5.5 with Streamparser 6.0.0. *)
open Legacy_fixture

let lines =
  [
    {
      input = "USING: kernel math";
      indents = [ ("", None); (";", None) ];
      tokens =
        [
          (0, 6, Some "keyword");
          (6, 7, None);
          (7, 13, Some "tag");
          (13, 14, None);
          (14, 18, Some "tag");
        ];
    };
    {
      input = "sequences ;";
      indents = [];
      tokens = [ (0, 9, Some "tag"); (9, 10, None); (10, 11, Some "keyword") ];
    };
    {
      input = "IN: example";
      indents = [];
      tokens = [ (0, 3, Some "keyword"); (3, 4, None); (4, 11, Some "tag") ];
    };
    {
      input = "USE: parser";
      indents = [];
      tokens = [ (0, 4, Some "keyword"); (4, 5, None); (5, 11, Some "tag") ];
    };
    {
      input = ": twice ( x -- y )";
      indents = [];
      tokens =
        [
          (0, 1, Some "keyword");
          (1, 2, None);
          (2, 7, Some "def");
          (7, 8, None);
          (8, 9, Some "bracket");
          (9, 10, None);
          (10, 11, Some "meta");
          (11, 12, None);
          (12, 14, Some "bracket");
          (14, 15, None);
          (15, 16, Some "meta");
          (16, 17, None);
          (17, 18, Some "bracket");
        ];
    };
    {
      input = "GENERIC read ( file -- value )";
      indents = [];
      tokens =
        [
          (0, 7, Some "keyword");
          (7, 8, None);
          (8, 12, Some "def");
          (12, 13, None);
          (13, 14, Some "bracket");
          (14, 15, None);
          (15, 19, Some "meta");
          (19, 20, None);
          (20, 22, Some "bracket");
          (22, 23, None);
          (23, 28, Some "meta");
          (28, 29, None);
          (29, 30, Some "bracket");
        ];
    };
    {
      input = "M: integer even? dup";
      indents = [];
      tokens =
        [
          (0, 2, Some "keyword");
          (2, 3, None);
          (3, 10, Some "def");
          (10, 11, None);
          (11, 16, Some "tag");
          (16, 17, None);
          (17, 20, Some "variable");
        ];
    };
    {
      input = "TUPLE: person name ;";
      indents = [];
      tokens =
        [
          (0, 6, Some "keyword");
          (6, 7, None);
          (7, 13, Some "def");
          (13, 14, None);
          (14, 18, Some "variable");
          (18, 19, None);
          (19, 20, Some "keyword");
        ];
    };
    { input = "#! script"; indents = []; tokens = [ (0, 9, Some "comment") ] };
    { input = "! comment"; indents = []; tokens = [ (0, 9, Some "comment") ] };
    {
      input = "0xabc 0o7 0b10 -42 42.5 ";
      indents = [];
      tokens =
        [
          (0, 5, Some "number");
          (5, 6, None);
          (6, 9, Some "number");
          (9, 10, None);
          (10, 14, Some "number");
          (14, 15, None);
          (15, 18, Some "number");
          (18, 19, None);
          (19, 23, Some "number");
          (23, 24, None);
        ];
    };
    {
      input = "t f if while [ ] { } + - = / * <tag> >out end? foo";
      indents = [];
      tokens =
        [
          (0, 1, Some "keyword");
          (1, 2, None);
          (2, 3, Some "keyword");
          (3, 4, None);
          (4, 6, Some "keyword");
          (6, 7, None);
          (7, 12, Some "keyword");
          (12, 13, None);
          (13, 14, Some "keyword");
          (14, 15, None);
          (15, 16, Some "keyword");
          (16, 17, None);
          (17, 18, Some "keyword");
          (18, 19, None);
          (19, 20, Some "keyword");
          (20, 21, None);
          (21, 22, Some "keyword");
          (22, 23, None);
          (23, 24, Some "keyword");
          (24, 25, None);
          (25, 26, Some "keyword");
          (26, 27, None);
          (27, 28, Some "keyword");
          (28, 29, None);
          (29, 30, Some "keyword");
          (30, 31, None);
          (31, 36, Some "builtin");
          (36, 37, None);
          (37, 41, Some "builtin");
          (41, 42, None);
          (42, 46, Some "builtin");
          (46, 47, None);
          (47, 50, Some "variable");
        ];
    };
    {
      input = "S\"quoted \\\" item\" tail";
      indents = [];
      tokens =
        [
          (0, 2, Some "string");
          (2, 17, Some "string");
          (17, 18, None);
          (18, 22, Some "variable");
        ];
    };
    {
      input = "\"\"\"multi";
      indents = [];
      tokens = [ (0, 3, Some "string"); (3, 8, Some "string") ];
    };
    {
      input = "line\"\"\" after";
      indents = [];
      tokens = [ (0, 7, Some "string"); (7, 8, None); (8, 13, Some "variable") ];
    };
    {
      input = "STRING: poem";
      indents = [];
      tokens = [ (0, 7, Some "keyword"); (7, 8, None); (8, 12, Some "string") ];
    };
    {
      input = "text with emoji \240\159\152\128";
      indents = [];
      tokens = [ (0, 18, Some "string") ];
    };
    { input = ""; indents = []; tokens = [] };
    { input = ";"; indents = []; tokens = [ (0, 1, Some "keyword") ] };
    { input = "name"; indents = []; tokens = [ (0, 4, Some "variable") ] };
    {
      input = "x";
      indents = [ ("", None); (";", None) ];
      tokens = [ (0, 1, Some "variable") ];
    };
  ]
