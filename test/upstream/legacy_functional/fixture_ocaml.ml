(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "oCaml" mode 2
    [
      ( "let rec x = List.map ~f ?arg `Foo [1; 0b10; 0b10.25; 0xAf; 0o77; 07; \
         1_000; 1.e+-4]",
        None,
        [
          (3, Some "keyword");
          (1, None);
          (3, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (4, Some "builtin");
          (1, Some "operator");
          (3, Some "variable");
          (1, None);
          (2, Some "variableName.special");
          (1, None);
          (4, Some "variableName.special");
          (1, None);
          (4, Some "quote");
          (1, None);
          (1, None);
          (1, Some "number");
          (1, None);
          (1, None);
          (4, Some "number");
          (1, None);
          (1, None);
          (7, Some "number");
          (1, None);
          (1, None);
          (4, Some "number");
          (1, None);
          (1, None);
          (4, Some "number");
          (1, None);
          (1, None);
          (2, Some "number");
          (1, None);
          (1, None);
          (5, Some "number");
          (1, None);
          (1, None);
          (6, Some "number");
          (1, None);
        ] );
      ("(* outer (* inner", None, [ (17, Some "comment") ]);
      ("", None, []);
      ( "  *) tail *) (*) end",
        None,
        [
          (2, None);
          (10, Some "comment");
          (1, None);
          (1, None);
          (1, Some "operator");
          (1, None);
          (1, None);
          (3, Some "keyword");
        ] );
      ( "let s = \"escape \\\" and",
        None,
        [
          (3, Some "keyword");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "operator");
          (1, None);
          (14, Some "string");
        ] );
      ( "  close\"; {|long",
        None,
        [
          (2, None); (6, Some "string"); (1, None); (1, None); (6, Some "string");
        ] );
      ( "  |} raise_notrace int true café α é 😀",
        None,
        [
          (2, None);
          (2, Some "string");
          (1, None);
          (13, Some "builtin");
          (1, None);
          (3, Some "type");
          (1, None);
          (4, Some "builtin");
          (1, None);
          (4, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, None);
          (2, Some "variable");
        ] );
      ( "a // b ; '? _ [] {}",
        None,
        [
          (1, Some "variable");
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, Some "variableName.special");
          (1, None);
          (1, Some "variable");
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, None);
          (1, None);
        ] );
      ( "(*)(**)",
        None,
        [ (1, None); (1, Some "operator"); (1, None); (4, Some "comment") ] );
    ];
  Harness.check_data mode ~block:("(*", "*)")
    ~completion:(69, "586f28ee0bc3974b3626eabad18c5761")
    ()
