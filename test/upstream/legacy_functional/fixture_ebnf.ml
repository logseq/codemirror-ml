(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "ebnf" mode 2
    [
      ( "%% %token %} %{ /skip // comment",
        None,
        [
          (2, Some "header");
          (1, None);
          (6, Some "keyword");
          (1, None);
          (2, Some "bracket");
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (5, Some "keyword");
          (1, None);
          (1, Some "atom");
          (1, Some "atom");
          (1, None);
          (7, Some "variableName.special");
        ] );
      ( "expr : 'lit' \"ab\\\"cd\" | [a-z] + - * ^ . ;",
        None,
        [
          (4, Some "def");
          (1, None);
          (1, Some "operator");
          (1, None);
          (5, Some "property");
          (1, None);
          (8, Some "property");
          (1, None);
          (1, Some "operator");
          (1, None);
          (1, Some "bracket");
          (3, Some "operator");
          (1, Some "bracket");
          (1, None);
          (1, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, None);
          (1, Some "operator");
        ] );
      ( "call(x) prop.name $1 $$ <<EOF>> returnValue =",
        None,
        [
          (4, Some "variable");
          (1, Some "bracket");
          (1, Some "variableName.special");
          (1, Some "bracket");
          (1, None);
          (4, Some "variable");
          (1, Some "atom");
          (4, Some "variableName.special");
          (1, None);
          (2, Some "variableName.special");
          (1, None);
          (2, Some "builtin");
          (1, None);
          (7, Some "builtin");
          (1, None);
          (6, Some "operator");
          (5, Some "def");
          (1, None);
          (1, None);
        ] );
      ("/* star * and", None, [ (13, Some "comment") ]);
      ("", None, []);
      ( "end */ (* mixed */",
        None,
        [ (6, Some "comment"); (1, None); (11, Some "comment") ] );
      ( "still *) A   : B /x \\x",
        None,
        [
          (8, Some "comment");
          (1, None);
          (1, Some "def");
          (3, None);
          (1, Some "operator");
          (1, None);
          (1, Some "variableName.special");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (1, Some "atom");
          (1, Some "variableName.special");
        ] );
      ( "word 'multi",
        None,
        [ (4, Some "variableName.special"); (1, None); (6, Some "property") ] );
      ( "line' [abc\\.x] () ]",
        None,
        [
          (5, Some "property");
          (1, None);
          (1, Some "bracket");
          (3, Some "operator");
          (1, Some "atom");
          (1, Some "atom");
          (1, Some "variableName.special");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
        ] );
      ("(* unclosed", None, [ (11, Some "comment") ]);
      ( "word *) next",
        None,
        [ (7, Some "comment"); (1, None); (4, Some "variableName.special") ] );
    ];
  Harness.check_data mode ()
