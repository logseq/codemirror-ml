(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "sml" mode 2
    [
      ( "structure S = struct // comment",
        None,
        [
          (9, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (6, Some "keyword");
          (1, None);
          (10, Some "comment");
        ] );
      ( "  datatype t = C of int (* object *)",
        None,
        [
          (2, None);
          (8, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (1, Some "variable");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (3, Some "builtin");
          (1, None);
          (12, Some "comment");
        ] );
      ( "  val x = {| raw",
        None,
        [
          (2, None);
          (3, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (6, Some "string");
        ] );
      ( "  content |} in true String",
        None,
        [
          (2, None);
          (10, Some "string");
          (1, None);
          (2, Some "keyword");
          (1, None);
          (4, Some "keyword");
          (1, None);
          (6, Some "variable");
        ] );
      ("end", None, [ (3, Some "keyword") ]);
    ];
  Harness.check_data mode ~line:"//" ~block:("(*", "*)")
    ~completion:(48, "31e4b7b0856706c988f11bb29369cc71")
    ()
