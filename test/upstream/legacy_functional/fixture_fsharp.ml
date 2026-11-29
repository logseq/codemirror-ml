(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "fSharp" mode 2
    [
      ( "let! value = Seq.map id // inline",
        None,
        [
          (3, Some "keyword");
          (1, Some "operator");
          (1, None);
          (5, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (3, Some "builtin");
          (1, Some "operator");
          (3, Some "variable");
          (1, None);
          (2, Some "variable");
          (1, None);
          (9, Some "comment");
        ] );
      ("(* first", None, [ (8, Some "comment") ]);
      ( " (* nested *) last *) private",
        None,
        [ (1, None); (20, Some "comment"); (1, None); (7, Some "keyword") ] );
      ( "{| raw |} \"text\" int false return! seq",
        None,
        [
          (9, Some "string");
          (1, None);
          (6, Some "string");
          (1, None);
          (3, Some "builtin");
          (1, None);
          (5, Some "builtin");
          (1, None);
          (6, Some "keyword");
          (1, Some "operator");
          (1, None);
          (3, Some "variable");
        ] );
    ];
  Harness.check_data mode ~line:"//" ~block:("(*", "*)")
    ~completion:(102, "71811b2454e32873dde22cf9bae3f9b4")
    ()
