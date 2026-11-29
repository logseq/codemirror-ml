(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "elm" mode 2
    [
      ( "module Main exposing (..)",
        None,
        [
          (6, Some "keyword");
          (1, None);
          (4, Some "type");
          (1, None);
          (8, Some "keyword");
          (1, None);
          (1, Some "builtin");
          (2, Some "keyword");
          (1, Some "builtin");
        ] );
      ( "import Html as H",
        None,
        [
          (6, Some "keyword");
          (1, None);
          (4, Some "type");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (1, Some "type");
        ] );
      ( "model = { field = True, x = 01, y = 1., z = 0x }",
        None,
        [
          (5, Some "def");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (1, Some "builtin");
          (1, None);
          (5, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (4, Some "type");
          (1, Some "builtin");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (1, Some "number");
          (1, Some "number");
          (1, Some "builtin");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (2, Some "number");
          (1, Some "builtin");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (2, Some "number");
          (1, None);
          (1, Some "builtin");
        ] );
      ( "main thing arg123 _ \"string\" 'c' 0.1e-5 + 1.e  \tbad",
        None,
        [
          (4, Some "def");
          (1, None);
          (5, Some "variable");
          (1, None);
          (6, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (8, Some "string");
          (1, None);
          (3, Some "string");
          (1, None);
          (6, Some "number");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (3, Some "number");
          (2, None);
          (1, Some "error");
          (3, Some "variable");
        ] );
      ("{- outer {- inner", None, [ (17, Some "comment") ]);
      ("let", None, [ (3, Some "keyword") ]);
      ("", None, []);
      ( "-} outer -} case x of",
        None,
        [
          (11, Some "comment");
          (1, None);
          (4, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (2, Some "keyword");
        ] );
      ("[glsl| void main() {", None, [ (20, Some "string") ]);
      ("  int x = 0;", None, [ (12, Some "string") ]);
      ( "|] [no,glsl] // --> after",
        None,
        [
          (2, Some "string");
          (1, None);
          (1, Some "builtin");
          (2, Some "variable");
          (1, Some "builtin");
          (4, Some "variable");
          (1, Some "builtin");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (9, Some "comment");
        ] );
      ( "test = \"\" \"\"\"begin",
        None,
        [
          (4, Some "def");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (2, Some "string");
          (1, None);
          (8, Some "string");
        ] );
      ("  raw \"\" text", None, [ (13, Some "string") ]);
      ( "\"\"\" alias Foo",
        None,
        [
          (3, Some "string");
          (1, None);
          (5, Some "keyword");
          (1, None);
          (3, Some "type");
        ] );
      ( "test = \"simple\" \"escape \\\" ok\" 'a' '\\''",
        None,
        [
          (4, Some "def");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (23, Some "string");
          (1, None);
          (8, Some "string");
        ] );
      ( "unfinished = \"not closed",
        None,
        [
          (10, Some "def");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (11, Some "error");
        ] );
      ( "words café 😀",
        None,
        [
          (5, Some "def");
          (1, None);
          (3, Some "variable");
          (1, Some "error");
          (1, None);
          (1, Some "error");
          (1, Some "error");
        ] );
    ];
  Harness.check_data mode ~line:"--" ()
