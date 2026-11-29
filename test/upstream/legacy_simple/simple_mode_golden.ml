(* Captured from Legacy Modes 6.5.5 with Streamparser 6.0.0. *)
open Legacy_fixture

let lines =
  [
    {
      input = "Open {{ \240\159\152\128x";
      indents = [ ("", Some 0); ("}", Some 0); ("!", Some 0) ];
      tokens =
        [
          (0, 4, Some "keyword modifier");
          (4, 5, Some "plain");
          (5, 7, Some "bracket");
          (7, 11, Some "string");
        ];
    };
    {
      input = "text}} next";
      indents = [ ("", None); ("}", None); ("}}", None) ];
      tokens =
        [
          (0, 4, Some "string");
          (4, 6, Some "bracket");
          (6, 7, Some "plain");
          (7, 8, Some "plain");
          (8, 9, Some "plain");
          (9, 10, Some "plain");
          (10, 11, Some "plain");
        ];
    };
    {
      input = " }! @abc";
      indents = [ ("", Some 2); ("}", Some 0); (" }! ", Some 0); ("!", Some 2) ];
      tokens =
        [
          (0, 2, Some "bracket");
          (2, 2, None);
          (2, 3, Some "operator");
          (3, 4, Some "plain");
          (4, 5, Some "ABC");
          (5, 8, None);
        ];
    };
    {
      input = "z:!";
      indents = [ ("", Some 0); ("}", Some 0); ("}}", Some 0); ("}", Some 0) ];
      tokens =
        [ (0, 1, Some "plain"); (1, 2, Some "plain"); (2, 3, Some "operator") ];
    };
    {
      input = "BLend";
      indents = [ ("", Some 0); ("!", Some 0); ("}", Some 0) ];
      tokens =
        [
          (0, 0, None);
          (0, 2, Some "atom");
          (2, 3, Some "plain");
          (3, 4, Some "plain");
          (4, 5, Some "plain");
        ];
    };
    {
      input = "A.a\226\128\168Q";
      indents = [ ("", Some 0); ("}", Some 0) ];
      tokens =
        [
          (0, 1, Some "definition local");
          (1, 2, Some "punctuation special");
          (2, 3, Some "plain");
          (3, 4, None);
          (4, 5, Some "plain");
        ];
    };
    {
      input = "Eab cb u";
      indents = [ ("", Some 0); ("}", Some 0) ];
      tokens =
        [
          (0, 1, Some "plain");
          (1, 2, Some "one");
          (2, 3, Some "two");
          (3, 4, Some "plain");
          (4, 5, Some "plain");
          (5, 5, Some "one");
          (5, 6, Some "two");
          (6, 7, Some "plain");
          (7, 8, Some "plain");
        ];
    };
    {
      input = "a+b";
      indents = [ ("", Some 0); ("}", Some 0) ];
      tokens = [ (0, 3, Some "string") ];
    };
  ]
