(* Captured from Legacy Modes 6.5.5 with Streamparser 6.0.0. *)
open Legacy_fixture

let lines =
  [
    {
      input = "fn launch() {";
      indents = [ ("", Some 0); ("}", Some 0); ("x", Some 0) ];
      tokens =
        [
          (0, 2, Some "keyword");
          (2, 3, None);
          (3, 9, Some "def");
          (9, 10, None);
          (10, 11, None);
          (11, 12, None);
          (12, 13, None);
        ];
    };
    {
      input = "\009let mut results = Some(0xffu16);";
      indents = [ ("", Some 2); ("}", Some 0); ("})]", Some 0) ];
      tokens =
        [
          (0, 1, None);
          (1, 8, Some "keyword");
          (8, 9, None);
          (9, 16, Some "def");
          (16, 17, None);
          (17, 18, Some "operator");
          (18, 19, None);
          (19, 23, Some "builtin");
          (23, 24, None);
          (24, 31, Some "number");
          (31, 32, None);
          (32, 33, None);
        ];
    };
    {
      input = "\009let a = [0b10, 0o7, 1.5e-2f32, 12usize];";
      indents = [ ("", Some 2); ("}", Some 0); ("}}", Some 0) ];
      tokens =
        [
          (0, 1, None);
          (1, 4, Some "keyword");
          (4, 5, None);
          (5, 6, Some "def");
          (6, 7, None);
          (7, 8, Some "operator");
          (8, 9, None);
          (9, 10, None);
          (10, 14, Some "number");
          (14, 15, None);
          (15, 16, None);
          (16, 19, Some "number");
          (19, 20, None);
          (20, 21, None);
          (21, 30, Some "number");
          (30, 31, None);
          (31, 32, None);
          (32, 39, Some "number");
          (39, 40, None);
          (40, 41, None);
        ];
    };
    {
      input = "#![allow(unused)]";
      indents = [];
      tokens = [ (0, 17, Some "meta") ];
    };
    {
      input = "macro_name!(result); // fine";
      indents = [];
      tokens =
        [
          (0, 11, Some "macroName");
          (11, 12, None);
          (12, 18, Some "variable");
          (18, 19, None);
          (19, 20, None);
          (20, 21, None);
          (21, 28, Some "comment");
        ];
    };
    {
      input = "b\"quote\\\" here\"; b'\\x12' 'x' '\\u{0000af}'";
      indents = [];
      tokens =
        [
          (0, 2, Some "string");
          (2, 14, Some "string");
          (14, 15, Some "string");
          (15, 16, None);
          (16, 17, None);
          (17, 24, Some "string special");
          (24, 25, None);
          (25, 28, Some "string special");
          (28, 29, None);
          (29, 41, Some "string special");
        ];
    };
    {
      input = "br\"raw";
      indents = [];
      tokens = [ (0, 3, Some "string"); (3, 6, Some "string") ];
    };
    {
      input = "string\" r##\"hash";
      indents = [];
      tokens =
        [
          (0, 6, Some "string");
          (6, 7, Some "string");
          (7, 8, None);
          (8, 12, Some "string");
          (12, 16, Some "string");
        ];
    };
    {
      input = "\" and \"# fence";
      indents = [];
      tokens =
        [
          (0, 6, Some "string");
          (6, 8, Some "string");
          (8, 9, None);
          (9, 14, Some "variable");
        ];
    };
    {
      input = "/* outer /* not nested";
      indents = [];
      tokens = [ (0, 2, Some "comment"); (2, 22, Some "comment") ];
    };
    { input = ""; indents = []; tokens = [] };
    {
      input = "*/ async enum RustType";
      indents = [];
      tokens =
        [
          (0, 2, Some "comment");
          (2, 3, None);
          (3, 8, Some "keyword");
          (8, 9, None);
          (9, 13, Some "keyword");
          (13, 14, None);
          (14, 22, Some "def");
        ];
    };
    {
      input = "async await pub Self Option Err false true unsized";
      indents = [];
      tokens =
        [
          (0, 5, Some "keyword");
          (5, 6, None);
          (6, 11, Some "keyword");
          (11, 12, None);
          (12, 15, Some "keyword");
          (15, 16, None);
          (16, 20, Some "atom");
          (20, 21, None);
          (21, 27, Some "atom");
          (27, 28, None);
          (28, 31, Some "builtin");
          (31, 32, None);
          (32, 37, Some "builtin");
          (37, 38, None);
          (38, 42, Some "builtin");
          (42, 43, None);
          (43, 50, Some "keyword");
        ];
    };
    {
      input = "123abc_else \240\159\152\128x";
      indents = [];
      tokens =
        [
          (0, 3, Some "number");
          (3, 11, Some "variable");
          (11, 12, None);
          (12, 13, None);
          (13, 14, None);
          (14, 15, Some "variable");
        ];
    };
    {
      input = "}";
      indents = [ ("", Some 2); ("}", Some 0); (" }", Some 2); ("x", Some 2) ];
      tokens = [ (0, 1, None) ];
    };
  ]
