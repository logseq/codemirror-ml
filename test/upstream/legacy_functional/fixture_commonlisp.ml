(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "commonLisp" mode 2
    [
      ( "(defun greet (x)",
        Some 0,
        [
          (1, Some "bracket");
          (5, Some "keyword");
          (1, None);
          (5, Some "variableName");
          (1, None);
          (1, Some "bracket");
          (1, Some "variableName");
          (1, Some "bracket");
        ] );
      ( "\t(format t \"hello ~A\" x))",
        Some 2,
        [
          (1, None);
          (1, Some "bracket");
          (6, Some "variableName");
          (1, None);
          (1, Some "atom");
          (1, None);
          (10, Some "string");
          (1, None);
          (1, Some "variableName");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "(foo   BAR",
        Some 0,
        [
          (1, Some "bracket");
          (3, Some "variableName");
          (3, None);
          (3, Some "variableName");
        ] );
      ( "       baz)",
        Some 7,
        [ (7, None); (3, Some "variableName"); (1, Some "bracket") ] );
      ( "(let* ((x #x1f) (y 1.5) (z -2d+3))",
        Some 0,
        [
          (1, Some "bracket");
          (4, Some "variableName");
          (1, None);
          (1, Some "bracket");
          (1, Some "bracket");
          (1, Some "variableName");
          (1, None);
          (4, Some "number");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (1, Some "variableName");
          (1, None);
          (1, Some "number");
          (2, Some "number");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (1, Some "variableName");
          (1, None);
          (5, Some "number");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "  (list #b+101 #o77 2/3 . .5 +.5 nil t :name &rest))",
        Some 6,
        [
          (2, None);
          (1, Some "bracket");
          (4, Some "variableName");
          (1, None);
          (6, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (1, Some "number");
          (2, Some "variableName");
          (1, None);
          (1, None);
          (1, None);
          (2, Some "number");
          (1, None);
          (3, Some "number");
          (1, None);
          (3, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, None);
          (5, Some "atom");
          (1, None);
          (5, Some "variableName.special");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "#(one #1= #2# #\\Space #:gensym) |a b| |bad",
        Some 0,
        [
          (2, Some "bracket");
          (3, Some "variableName");
          (1, None);
          (2, Some "error");
          (1, Some "variableName");
          (1, None);
          (3, None);
          (1, None);
          (7, Some "string.special");
          (1, None);
          (8, Some "meta");
          (1, Some "bracket");
          (1, None);
          (5, Some "variableName");
          (1, None);
          (4, Some "error");
        ] );
      ("#| first", Some 0, [ (8, Some "comment") ]);
      ("", Some 0, []);
      ( "   rest |# ; tail",
        Some 0,
        [ (10, Some "comment"); (1, None); (6, Some "comment") ] );
      ( "(with-open-file (path \"abc\\\"",
        Some 0,
        [
          (1, Some "bracket");
          (14, Some "keyword");
          (1, None);
          (1, Some "bracket");
          (4, Some "variableName");
          (1, None);
          (6, Some "string");
        ] );
      (" continued\")", Some 22, [ (11, Some "string"); (1, Some "bracket") ]);
      ( " x)",
        Some 2,
        [ (1, None); (1, Some "variableName"); (1, Some "bracket") ] );
      ( "\\abc name\\ with\\ spaces _ ' ` , @",
        Some 0,
        [
          (4, Some "variableName");
          (1, None);
          (18, Some "variableName");
          (1, None);
          (1, Some "variableName");
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, None);
        ] );
      ( "(\\( when)",
        Some 0,
        [
          (1, Some "bracket");
          (2, Some "bracket");
          (1, None);
          (4, Some "keyword");
          (1, Some "bracket");
        ] );
      ("(cond", Some 1, [ (1, Some "bracket"); (4, Some "keyword") ]);
      ( " x)",
        Some 2,
        [ (1, None); (1, Some "variableName"); (1, Some "bracket") ] );
    ];
  Harness.check_data mode ~line:";;" ~block:("#|", "|#")
    ~brackets:[ "("; "["; "{"; "\"" ] ()
