(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "scheme" mode 2
    [
      ( "(define (fold k first list)",
        Some 0,
        [
          (1, Some "bracket");
          (6, Some "builtin");
          (1, None);
          (1, Some "bracket");
          (4, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (5, Some "variable");
          (1, None);
          (4, Some "builtin");
          (1, Some "bracket");
        ] );
      ( "\t(if list",
        Some 2,
        [
          (1, None);
          (1, Some "bracket");
          (2, Some "builtin");
          (1, None);
          (4, Some "builtin");
        ] );
      ( "      (fold k (k first 1) (cdr list))",
        Some 8,
        [
          (6, None);
          (1, Some "bracket");
          (4, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "bracket");
          (1, Some "variable");
          (1, None);
          (5, Some "variable");
          (1, None);
          (1, Some "number");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (3, Some "builtin");
          (1, None);
          (4, Some "builtin");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "    first))",
        Some 8,
        [
          (4, None);
          (5, Some "variable");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "  (+ 1  .5 -1 +1 1.e-1 2/3 +i 2+3i 1@2 #b101 #o17 #xAB #d1 #i#xA \
         #x#eFF #e3.0 #xG 1#",
        Some 0,
        [
          (2, None);
          (1, Some "bracket");
          (1, Some "variable");
          (1, None);
          (1, Some "number");
          (2, None);
          (2, Some "number");
          (1, None);
          (2, Some "variable");
          (1, None);
          (2, Some "variable");
          (1, None);
          (5, Some "number");
          (1, None);
          (3, Some "number");
          (1, None);
          (2, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (3, Some "number");
          (1, None);
          (5, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (3, Some "number");
          (1, None);
          (5, Some "number");
          (1, None);
          (6, Some "number");
          (1, None);
          (5, Some "number");
          (1, None);
          (2, None);
          (1, Some "variable");
          (1, None);
          (2, Some "number");
        ] );
      ( "  #I#B+101i #b1# #d10##.## #true #false #\\a .x 1. [5] (lambda λ))",
        Some 5,
        [
          (2, None);
          (9, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (9, Some "number");
          (1, None);
          (2, Some "atom");
          (3, Some "variable");
          (1, None);
          (2, Some "atom");
          (4, Some "variable");
          (1, None);
          (1, None);
          (2, Some "variable");
          (1, None);
          (2, Some "variable");
          (1, None);
          (2, Some "number");
          (1, None);
          (1, Some "bracket");
          (1, Some "variable");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (6, Some "builtin");
          (1, None);
          (1, Some "builtin");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "'(list (quote x) [a]) #; (skip ; comment",
        Some 2,
        [
          (1, Some "atom");
          (1, Some "atom");
          (4, Some "atom");
          (1, None);
          (1, Some "atom");
          (5, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, Some "atom");
          (1, None);
          (1, Some "atom");
          (1, Some "atom");
          (1, Some "atom");
          (1, Some "atom");
          (1, None);
          (2, Some "comment");
          (1, None);
          (1, Some "comment");
          (4, Some "comment");
          (1, None);
          (9, Some "comment");
        ] );
      ( "   [a b] end) live #; atom live",
        Some 26,
        [
          (3, None);
          (1, Some "comment");
          (1, Some "comment");
          (1, None);
          (1, Some "comment");
          (1, Some "comment");
          (1, None);
          (3, Some "comment");
          (1, Some "comment");
          (1, None);
          (4, Some "variable");
          (1, None);
          (2, Some "comment");
          (1, None);
          (4, Some "comment");
          (1, None);
          (4, Some "variable");
        ] );
      ( "#; ) #; [x (y)] ]",
        Some 0,
        [
          (2, Some "comment");
          (1, None);
          (0, Some "comment");
          (1, Some "bracket");
          (1, None);
          (2, Some "comment");
          (1, None);
          (1, Some "comment");
          (1, Some "comment");
          (1, None);
          (1, Some "comment");
          (1, Some "comment");
          (1, Some "comment");
          (1, Some "comment");
          (1, None);
          (1, Some "bracket");
        ] );
      ( "[define value [a",
        Some 0,
        [
          (1, Some "bracket");
          (6, Some "builtin");
          (1, None);
          (5, Some "variable");
          (1, None);
          (1, Some "bracket");
          (1, Some "variable");
        ] );
      ( "    b] )",
        Some 15,
        [
          (4, None);
          (1, Some "variable");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
        ] );
      ("  ]", Some 2, [ (2, None); (1, Some "bracket") ]);
      ("|multi \\|", Some 0, [ (1, Some "symbol"); (8, Some "symbol") ]);
      ( "   end| \"multi x",
        Some 0,
        [
          (3, None);
          (4, Some "symbol");
          (1, None);
          (1, Some "string");
          (7, Some "string");
        ] );
      ("", Some 3, []);
      ( " more \\\" char\" #| begin",
        Some 3,
        [
          (1, None);
          (13, Some "string");
          (1, None);
          (2, Some "comment");
          (1, None);
          (5, Some "comment");
        ] );
      ( "  end |# after",
        Some 1,
        [ (2, None); (6, Some "comment"); (1, None); (5, Some "variable") ] );
      ("  \t ; at root", Some 2, [ (4, None); (9, Some "comment") ]);
    ];
  Harness.check_data mode ~line:";;" ~brackets:[ "("; "["; "{"; "\"" ] ()
