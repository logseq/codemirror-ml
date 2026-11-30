open Codemirror_ml_legacy_modes
module Stream = Mode.Stream

let tokens (mode : _ Mode.t) state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text line) in
  let rec next acc =
    if Stream.eol stream then List.rev acc
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let width = Stream.pos stream - start in
      if width <= 0 then failwith "Literate Haskell tokenizer did not advance";
      next ((width, style) :: acc)
  in
  if line = "" then mode.blank_line state 2;
  next []

let () =
  let mode = Haskell_literate.haskell_literate in
  let state = mode.start_state 2 in
  let check state (line, expected) =
    let actual = tokens mode state line in
    if actual <> expected then
      failwith
        (Printf.sprintf "Literate Haskell styles differed on line %S" line)
  in
  (* Line-local spans recorded from CodeMirror 5.65.18. *)
  List.iter (check state)
    [
      ("Chapter 🚀", [ (10, Some "comment") ]);
      (" > let x = 0", [ (12, Some "comment") ]);
      ({|\begin{code}|}, [ (12, Some "comment") ]);
      ("let x = 0", [ (9, Some "comment") ]);
      ({|\end{code}|}, [ (10, Some "comment") ]);
      (">{- open", [ (1, Some "meta"); (7, Some "comment") ]);
      ("prose -}", [ (8, Some "comment") ]);
      ("", []);
    ];
  let snapshot = mode.copy_state state in
  let closing =
    ( ">-} let x = 1",
      [
        (1, Some "meta");
        (2, Some "comment");
        (1, None);
        (3, Some "keyword");
        (1, None);
        (1, Some "variable");
        (1, None);
        (1, Some "keyword");
        (1, None);
        (1, Some "number");
      ] )
  in
  check state closing;
  (* Consuming a code line must leave the saved Haskell lexer independent. *)
  List.iter (check snapshot)
    [
      (">still comment", [ (1, Some "meta"); (13, Some "comment") ]);
      closing;
      ( ">>= f",
        [ (1, Some "meta"); (2, Some "builtin"); (1, None); (1, Some "variable") ]
      );
      (">", [ (1, Some "meta") ]);
    ]
