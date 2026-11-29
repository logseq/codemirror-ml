open Codemirror_ml_legacy_modes
module Editor = Codemirror_ml_state.Editor_state

let check_line mode state label input expected =
  let stream = Mode.Stream.create ~tab_size:4 ~indent_unit:2 input in
  if Mode.Stream.eol stream then mode.Mode.Parser.blank_line state 2;
  let trace = Buffer.create 128 in
  while not (Mode.Stream.eol stream) do
    let start = Mode.Stream.pos stream in
    Mode.Stream.set_start stream start;
    let style = mode.token stream state in
    let stop = Mode.Stream.pos stream in
    if stop <= start then
      failwith (Printf.sprintf "%s made no progress on %S" mode.name label);
    if start <> 0 then Buffer.add_char trace ' ';
    Printf.bprintf trace "%d:%s" stop (Option.value style ~default:"_")
  done;
  let actual = Buffer.contents trace in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s on %S\nexpected %s\nreceived %s" mode.name label
         expected actual)

let check mode state examples =
  List.iter
    (fun (input, expected) ->
      check_line mode state input (Mode.text input) expected)
    examples

let verify mode lexical multiline seed left right =
  let start () = mode.Mode.Parser.start_state 2 in
  check mode (start ()) lexical;
  let state = start () in
  check mode state multiline;
  assert (mode.indent state (Mode.text "\tend") ~unit_width:4 = None);
  assert mode.merge_tokens;
  let state = start () in
  check mode state seed;
  let copy = mode.copy_state state in
  check mode state left;
  check mode copy right

let () =
  let open Fixtures in
  let mathematica = Mathematica.mathematica and fortran = Fortran.fortran in
  assert (mathematica.name = "mathematica" && fortran.name = "fortran");
  verify mathematica mathematica_lexical mathematica_state mathematica_seed
    mathematica_left mathematica_right;
  verify fortran fortran_lexical fortran_state fortran_seed fortran_left
    fortran_right;
  let lone_surrogates =
    Result.get_ok (Mode.Text.of_code_units [| 0xd800; 120; 32; 0xdc00; 89 |])
  in
  check_line mathematica
    (mathematica.start_state 2)
    "lone surrogates" lone_surrogates "1:error 2:keyword 3:_ 4:error 5:keyword";
  check_line fortran (fortran.start_state 2) "lone surrogates" lone_surrogates
    "2:variable 3:_ 5:variable";
  let metadata = Option.get mathematica.language_data in
  let extension =
    Codemirror_ml_state.Facet.of_ Editor.language_data (fun _ _ _ ->
        [ metadata ])
  in
  let editor = Editor.create ~extensions:extension () in
  assert (List.length metadata = 1);
  assert (
    Editor.language_data_at editor Mode.comment_tokens 0
    = [ { Mode.line = None; block = Some { open_ = "(*"; close = "*)" } } ]);
  assert (Option.is_none fortran.language_data)
