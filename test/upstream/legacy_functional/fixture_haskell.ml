(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "haskell" mode 2
    [
      ( "module Main where",
        None,
        [
          (6, Some "keyword");
          (1, None);
          (4, Some "type");
          (1, None);
          (5, Some "keyword");
        ] );
      ( "import Data.List as L",
        None,
        [
          (6, Some "keyword");
          (1, None);
          (5, Some "qualifier");
          (4, Some "type");
          (1, None);
          (2, Some "variable");
          (1, None);
          (1, Some "type");
        ] );
      ( "f x = map (+1) x -- comment",
        None,
        [
          (1, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (3, Some "builtin");
          (1, None);
          (1, None);
          (1, Some "builtin");
          (1, Some "number");
          (1, None);
          (1, None);
          (1, Some "variable");
          (1, None);
          (10, Some "comment");
        ] );
      ( "g _ True Nothing :: [Int]",
        None,
        [
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (4, Some "builtin");
          (1, None);
          (7, Some "builtin");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (1, None);
          (3, Some "builtin");
          (1, None);
        ] );
      ( "x = 0xFA 0X 0o123 0o 003 012.3e+5 1.e-3 2.1E ../ a'b Ä é aß 😀",
        None,
        [
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (4, Some "integer");
          (1, None);
          (2, Some "integer");
          (1, None);
          (5, Some "number");
          (1, None);
          (2, Some "number");
          (1, None);
          (3, Some "number");
          (1, None);
          (8, Some "number");
          (1, None);
          (1, Some "number");
          (1, Some "builtin");
          (1, Some "variable");
          (1, Some "builtin");
          (1, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (2, Some "keyword");
          (1, Some "builtin");
          (1, None);
          (3, Some "variable");
          (1, None);
          (1, Some "error");
          (1, None);
          (1, Some "error");
          (1, None);
          (2, Some "variable");
          (1, None);
          (1, Some "error");
          (1, Some "error");
        ] );
      ( "h = {- first {- inner",
        None,
        [
          (1, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (17, Some "comment");
        ] );
      ("map", None, [ (3, Some "builtin") ]);
      ("", None, []);
      ( " -} outer -} {-# LANGUAGE",
        None,
        [ (12, Some "comment"); (1, None); (12, Some "meta") ] );
      ( " OverloadedStrings #-} x",
        None,
        [ (22, Some "meta"); (1, None); (1, Some "variable") ] );
      ( "x --+ y ---| z --> w ---- next is comment",
        None,
        [
          (1, Some "variable");
          (1, None);
          (3, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (4, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (3, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (20, Some "comment");
        ] );
      ( "quote = 'x' '\\n' 'ab' \"one\\&two\"",
        None,
        [
          (5, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (3, Some "string");
          (1, None);
          (4, Some "string");
          (1, None);
          (2, Some "error");
          (2, Some "variable");
          (1, None);
          (10, Some "string");
        ] );
      ( "gap = \"a\\",
        None,
        [
          (3, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (3, Some "string");
        ] );
      ("\\b\"", None, [ (3, Some "string") ]);
      ( "failed = \"a\\  bad",
        None,
        [
          (6, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (4, Some "string");
          (1, Some "error");
          (3, Some "variable");
        ] );
      ("\"bare unterminated", None, [ (18, Some "error") ]);
      ( "last = \"one\"",
        None,
        [
          (4, Some "builtin");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (5, Some "string");
        ] );
    ];
  Harness.check_data mode ~line:"--" ~block:("{-", "-}") ()
