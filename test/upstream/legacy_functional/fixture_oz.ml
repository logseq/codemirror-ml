(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "oz" mode 2
    [
      ("end", Some (-2), [ (3, Some "keyword") ]);
      ( "local X in",
        Some 0,
        [
          (5, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (2, Some "keyword");
        ] );
      ( "   proc {P X} X = 42 end",
        Some 0,
        [
          (3, None);
          (4, Some "keyword");
          (1, None);
          (1, Some "bracket");
          (1, Some "def");
          (1, None);
          (1, Some "variable");
          (1, Some "bracket");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (2, Some "number");
          (1, None);
          (3, Some "keyword");
        ] );
      ( "   fun {$ A} A end",
        Some 0,
        [
          (3, None);
          (3, Some "keyword");
          (1, None);
          (1, Some "bracket");
          (1, Some "def");
          (1, None);
          (1, Some "variable");
          (1, Some "bracket");
          (1, None);
          (1, Some "variable");
          (1, None);
          (3, Some "keyword");
        ] );
      ( "   class Pascal from Object",
        Some 0,
        [
          (3, None);
          (5, Some "keyword");
          (1, None);
          (6, Some "type");
          (1, None);
          (4, Some "keyword");
          (1, None);
          (6, Some "variable");
        ] );
      ( "      meth get(X) X = @value end",
        Some 2,
        [
          (6, None);
          (4, Some "keyword");
          (1, None);
          (3, Some "def");
          (2, Some "variable");
          (1, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (1, Some "operator");
          (5, Some "variable");
          (1, None);
          (3, Some "keyword");
        ] );
      ( "      meth `hello there`(X) skip end",
        Some 2,
        [
          (6, None);
          (4, Some "keyword");
          (1, None);
          (13, Some "def");
          (2, Some "variable");
          (1, Some "variable");
          (1, None);
          (4, Some "variable");
          (1, None);
          (3, Some "keyword");
        ] );
      ("   end", Some 0, [ (3, None); (3, Some "keyword") ]);
      ("[]", Some (-2), [ (2, Some "keyword") ]);
      ( "elseif A >: 0 then",
        Some (-2),
        [
          (6, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (2, Some "operator");
          (1, None);
          (1, Some "number");
          (1, None);
          (4, Some "keyword");
        ] );
      ( " e =<: >=: ::: ... <- := =< >= <= <: >: =: \\=: !! == ::",
        Some 0,
        [
          (1, None);
          (1, Some "variable");
          (1, None);
          (3, Some "operator");
          (1, None);
          (3, Some "operator");
          (1, None);
          (3, Some "operator");
          (1, None);
          (3, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, Some "variable");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
          (1, None);
          (2, Some "operator");
        ] );
      ( "  0 01 ~0xA 0xFF 0xA.1 0xAex ~5.25e~2 1e-2 1e+2 ~no",
        Some 0,
        [
          (2, None);
          (1, Some "number");
          (1, None);
          (2, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (3, Some "number");
          (1, Some "operator");
          (1, Some "number");
          (1, None);
          (4, Some "number");
          (1, Some "variable");
          (1, None);
          (8, Some "number");
          (1, None);
          (1, Some "number");
          (1, Some "variable");
          (1, Some "operator");
          (1, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (1, None);
          (2, Some "variable");
        ] );
      ( "   nil true false unit or divide self ; % tail",
        Some 0,
        [
          (3, None);
          (3, Some "atom");
          (1, None);
          (4, Some "atom");
          (1, None);
          (5, Some "atom");
          (1, None);
          (4, Some "atom");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (6, Some "variable");
          (1, None);
          (4, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (6, Some "comment");
        ] );
      ("  /* begin", Some 2, [ (2, None); (8, Some "comment") ]);
      ( "   stuff */ end",
        Some 2,
        [ (11, Some "comment"); (1, None); (3, Some "keyword") ] );
      ( " x = \"bare",
        Some 0,
        [
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (5, Some "string");
        ] );
      ( " y = \"continued\\",
        Some 0,
        [
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (11, Some "string");
        ] );
      ( " end\" 'atom' X",
        Some (-2),
        [
          (5, Some "string");
          (1, None);
          (6, Some "string");
          (1, None);
          (1, Some "variable");
        ] );
      ( " fun bad end",
        Some 0,
        [
          (1, None);
          (3, Some "keyword");
          (1, None);
          (0, None);
          (3, Some "variable");
          (1, None);
          (3, Some "keyword");
        ] );
      ( " class lower end",
        Some 0,
        [
          (1, None);
          (5, Some "keyword");
          (1, None);
          (0, Some "type");
          (5, Some "variable");
          (1, None);
          (3, Some "keyword");
        ] );
      ( " meth 42 end",
        Some 0,
        [
          (1, None);
          (4, Some "keyword");
          (1, None);
          (0, Some "def");
          (2, Some "number");
          (1, None);
          (3, Some "keyword");
        ] );
      ( " fun {`` X} end",
        Some 0,
        [
          (1, None);
          (3, Some "keyword");
          (1, None);
          (1, Some "bracket");
          (0, Some "def");
          (1, Some "variable");
          (1, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, Some "bracket");
          (1, None);
          (3, Some "keyword");
        ] );
      ( " x[]",
        Some (-2),
        [ (1, None); (1, Some "variable"); (2, Some "keyword") ] );
      ( "not_fun functor end",
        Some 0,
        [
          (7, Some "variable");
          (1, None);
          (7, Some "keyword");
          (1, None);
          (3, Some "keyword");
        ] );
      ( " foo trueé methé end",
        Some 0,
        [
          (1, None);
          (3, Some "variable");
          (1, None);
          (4, Some "atom");
          (1, Some "variable");
          (1, None);
          (4, Some "keyword");
          (0, Some "def");
          (1, Some "variable");
          (1, None);
          (3, Some "keyword");
        ] );
    ];
  Harness.check_data mode ~line:"%" ~block:("/*", "*/") ()
