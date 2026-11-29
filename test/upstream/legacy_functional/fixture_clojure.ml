(* Expected raw token calls and indentation from @codemirror/legacy-modes 6.5.5. *)
let check mode =
  Harness.run "clojure" mode 2
    [
      ( "(defn hello [x]",
        Some 0,
        [
          (1, Some "bracket");
          (4, Some "keyword");
          (1, None);
          (5, Some "variable");
          (1, None);
          (1, Some "bracket");
          (1, Some "variable");
          (1, Some "bracket");
        ] );
      ( "\t(let [v 1.4M]",
        Some 2,
        [
          (1, None);
          (1, Some "bracket");
          (3, Some "keyword");
          (1, None);
          (1, Some "bracket");
          (1, Some "variable");
          (1, None);
          (4, Some "number");
          (1, Some "bracket");
        ] );
      ( "    (str \"emoji 😀\" v)))",
        Some 6,
        [
          (4, None);
          (1, Some "bracket");
          (3, Some "keyword");
          (1, None);
          (10, Some "string");
          (1, None);
          (1, Some "variable");
          (1, Some "bracket");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
      ( "(custom-fn first",
        Some 0,
        [
          (1, Some "bracket");
          (9, Some "builtin");
          (1, None);
          (5, Some "keyword");
        ] );
      ( "           second)",
        Some 11,
        [ (11, None); (6, Some "keyword"); (1, Some "bracket") ] );
      ( "[body [x]] {:name foo/bar foo.bar/baz foo / /bad 1/2 16rF 0xFF -1e-2 \
         1z}",
        Some 0,
        [
          (1, Some "bracket");
          (4, Some "variable");
          (1, None);
          (1, Some "bracket");
          (1, Some "variable");
          (1, Some "bracket");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (5, Some "atom");
          (1, None);
          (7, Some "variable");
          (1, None);
          (11, Some "variable");
          (1, None);
          (3, Some "variable");
          (1, None);
          (1, Some "keyword");
          (1, None);
          (4, Some "variable");
          (1, None);
          (3, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (4, Some "number");
          (1, None);
          (5, Some "number");
          (1, None);
          (2, Some "error");
          (1, Some "bracket");
        ] );
      ( "##Inf \\newline \\a \\u00AE \\) ^:private 'foo @a `foo ~a, nil false \
         true",
        Some 0,
        [
          (1, Some "meta");
          (1, Some "meta");
          (3, Some "variable");
          (1, None);
          (8, Some "string.special");
          (1, None);
          (2, Some "string.special");
          (1, None);
          (6, Some "string.special");
          (1, None);
          (2, Some "string.special");
          (1, None);
          (1, Some "meta");
          (8, Some "atom");
          (1, None);
          (1, Some "meta");
          (3, Some "variable");
          (1, None);
          (1, Some "meta");
          (1, Some "variable");
          (1, None);
          (1, Some "meta");
          (3, Some "variable");
          (1, None);
          (1, Some "meta");
          (1, Some "variable");
          (1, None);
          (1, None);
          (3, Some "atom");
          (1, None);
          (5, Some "atom");
          (1, None);
          (4, Some "atom");
        ] );
      ( "(comment (str \"x\")",
        Some 0,
        [ (1, Some "bracket"); (17, Some "comment") ] );
      ("  (second", Some 1, [ (9, Some "comment") ]);
      ("", Some 1, []);
      ( "  value) later)",
        Some 1,
        [
          (7, Some "comment");
          (1, Some "bracket");
          (1, None);
          (5, Some "variable");
          (1, Some "bracket");
        ] );
      ( "(str \"escaped \\\" quote",
        Some 0,
        [
          (1, Some "bracket");
          (3, Some "keyword");
          (1, None);
          (17, Some "string");
        ] );
      ( "  continued\" after) ; trailing",
        Some 5,
        [
          (12, Some "string");
          (1, None);
          (5, Some "variable");
          (1, Some "bracket");
          (1, None);
          (10, Some "comment");
        ] );
      ( "(foo) (if",
        Some 0,
        [
          (1, Some "bracket");
          (3, Some "builtin");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (2, Some "keyword");
        ] );
      ( "  value) (nested (call",
        Some 8,
        [
          (2, None);
          (5, Some "variable");
          (1, Some "bracket");
          (1, None);
          (1, Some "bracket");
          (6, Some "builtin");
          (1, None);
          (1, Some "bracket");
          (4, Some "builtin");
        ] );
      ( "    a b))",
        Some 18,
        [
          (4, None);
          (1, Some "variable");
          (1, None);
          (1, Some "variable");
          (1, Some "bracket");
          (1, Some "bracket");
        ] );
    ];
  Harness.check_data mode ~line:";;" ~brackets:[ "("; "["; "{"; "\"" ]
    ~completion:(668, "0aab4fe9e57b418014ee562bf6f73b59")
    ()
