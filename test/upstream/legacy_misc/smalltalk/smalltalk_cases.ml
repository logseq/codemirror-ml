(* Traces derived from Legacy Modes 6.5.5 and StringStream 6.0.0.
   Every position is the exclusive UTF-16 end offset of one tokenizer call. *)

module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let get_data : type a. a Key.t -> Data.value -> a option =
 fun key (Data.Value (other, value)) ->
  match Key.equal key other with Some Key.Refl -> Some value | None -> None

let mode = Legacy.Smalltalk.smalltalk

let trace ?(unit = 2) state input =
  let stream = Stream.create ~tab_size:4 ~indent_unit:unit (Mode.text input) in
  if Stream.eol stream then mode.blank_line state unit;
  let rec tokens acc =
    if Stream.eol stream then String.concat " " (List.rev acc)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if start >= stop then failwith ("No progress in " ^ input);
      let item =
        match style with
        | None -> string_of_int stop
        | Some style -> Printf.sprintf "%d:%s" stop style
      in
      tokens (item :: acc)
  in
  tokens []

let check_token state (input, expected) =
  let actual = trace state input in
  if actual <> expected then
    failwith
      (Printf.sprintf "%S\nExpected: %s\nActual:   %s" input expected actual)

let check_indent ?(unit = 2) state after expected =
  let actual = mode.indent state (Mode.text after) ~unit_width:unit in
  assert (actual = Some expected)

let smalltalk_cases =
  [
    ("| left and right", "1 2 16:variable", (0, 0, 0));
    ( " | left := trueish.",
      "1 2 3 7:variable 8 10:operator 11 18:keyword 19:operator",
      (1, -2, 1) );
    ( "[ :each | each printString; yourself.",
      "1:bracket 2 3:operator 7:variable 8 9:operator 10 14:variable 15 26 \
       27:operator 28 36 37:operator",
      (2, 0, 2) );
    ( "  #hello #. #{} #'ele",
      "2 8:string.special 9 10:meta 11:operator 12 13:meta 14:bracket \
       15:bracket 16 21:string.special",
      (2, 2, 2) );
    ( "  phant' . #('double' $a $<tab> $< >",
      "2 8:string.special 9 10:operator 11 12:meta 13:bracket 21:string 22 \
       24:string.special 25 31:string.special 32 35:string.special 36:operator",
      (2, 0, 2) );
    ("  ) ]", "2 3:bracket 4 5:bracket", (0, -2, 0));
    ("\"comment starts", "15:comment", (0, 0, 0));
    ( "    padded \" self := $🦥. falseValue",
      "4 12:comment 13 17:keyword 18 20:operator 21 23:string.special 24 \
       25:operator 26 36:keyword",
      (4, -2, 4) );
    ( "'a''b' nilMaybe self super thisContext false end",
      "3:string 6:string 7 15 16 20 21 26 27 38 39 44 45 48",
      (0, -2, 0) );
    ( "[[ 16rF 2a * foo",
      "1:bracket 2:bracket 3 7:number 8 10:number 11 12:operator 13 16:variable",
      (4, 2, 4) );
    ("   z ]", "3 4 5 6:bracket", (1, 0, 1));
    ("", "", (2, 0, 2));
    ("]", "1:bracket", (0, -2, 0));
    ("  [ 'not closed", "2 3:bracket 4 15:string", (2, 2, 2));
    ("    text", "4 8:string", (4, 4, 4));
    ("  ' ]", "2 3:string 4 5:bracket", (0, -2, 0));
    ("🦥 self", "1 2 3 7", (0, -2, 0));
  ]

let () =
  assert (mode.name = "smalltalk" && mode.merge_tokens);
  let state = mode.start_state 2 in
  List.iter
    (fun (input, tokens, (next, close, spaced_close)) ->
      check_token state (input, tokens);
      check_indent state "next" next;
      check_indent state "]" close;
      check_indent state " ]" spaced_close)
    smalltalk_cases;

  let state = mode.start_state 2 in
  assert (trace ~unit:3 state "\t[" = "1 2:bracket");
  check_indent ~unit:3 state "open" 7;
  check_indent ~unit:6 state "open" 14;
  assert (mode.indent_number state (Mode.text "open") ~unit_width:2
          = Some 4.666666666666666);

  let state = mode.start_state 2 in
  check_token state ("|", "1");
  let saved = mode.copy_state state in
  check_token state ("|", "1");
  check_token state ("falseness", "9:keyword");
  check_token saved ("lit|true", "3:variable 4 8:keyword");
  check_token state ("[ 'open", "1:bracket 2 7:string");
  let saved = mode.copy_state state in
  check_token state ("' ]", "1:string 2 3:bracket");
  check_indent state "]" (-2);
  check_indent saved "]" 2;

  let data = Option.get mode.language_data in
  assert (List.length data = 1);
  let electric =
    Option.get (List.find_map (get_data Mode.indent_on_input) data)
  in
  List.iter
    (fun input -> assert (electric (Mode.text input)))
    [ "]"; "\t ]"; "\u{feff}]" ];
  List.iter
    (fun input -> assert (not (electric (Mode.text input))))
    [ " ] "; "x]"; "]\n"; "" ]
