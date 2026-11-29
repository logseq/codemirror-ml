(* Token, indent, and metadata expectations from @codemirror/legacy-modes
   6.5.5, commit cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copy behavior uses the default shallow copy from @codemirror/language 6.13.1. *)

module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Key = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let mode = Legacy.Vhdl.vhdl
let text = Mode.text

let get label = function
  | Some value -> value
  | None -> failwith ("Missing " ^ label)

let rec value : type a. a Key.t -> Data.value list -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (actual, data) :: rest -> (
      match Key.equal key actual with
      | Some Key.Refl -> Some data
      | None -> value key rest)

let token state stream =
  let from = Stream.pos stream in
  Stream.set_start stream from;
  let style = mode.token stream state in
  let to_ = Stream.pos stream in
  if to_ <= from then failwith "VHDL token failed to advance";
  (from, to_, style)

let pp_token (from, to_, style) =
  Printf.sprintf "(%d, %d, %s)" from to_ (Option.value ~default:"null" style)

let tokens label ~unit_width state source expected =
  let stream = Stream.create ~tab_size:4 ~indent_unit:unit_width source in
  if Stream.eol stream then mode.blank_line state unit_width;
  let rec scan reverse =
    if Stream.eol stream then List.rev reverse
    else scan (token state stream :: reverse)
  in
  let actual = scan [] in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected [%s], got [%s]" label
         (String.concat "; " (List.map pp_token expected))
         (String.concat "; " (List.map pp_token actual)))

let indent label state ~unit_width cases =
  List.iter
    (fun (after, expected) ->
      let actual = get "indent" (mode.indent state (text after) ~unit_width) in
      if actual <> expected then
        failwith
          (Printf.sprintf "%s: indent for %S was %d, expected %d" label after
             actual expected))
    cases

let keyword = Some "keyword"
let variable = Some "variable"
let number = Some "number"
let operator = Some "operator"
let meta = Some "meta"
let comment = Some "comment"
let single = Some "string"
let double = Some "string.special"

let lexical () =
  let state = mode.start_state 2 in
  List.iter
    (fun (source, expected) ->
      tokens source ~unit_width:2 state (text source) expected)
    [
      ( "library IEEE;",
        [ (0, 7, keyword); (7, 8, None); (8, 12, variable); (12, 13, None) ] );
      ( "use IEEE.std_logic_1164.all;",
        [
          (0, 3, keyword);
          (3, 4, None);
          (4, 8, variable);
          (8, 9, None);
          (9, 23, variable);
          (23, 24, None);
          (24, 27, keyword);
          (27, 28, None);
        ] );
      ( "entity Demo is",
        [
          (0, 6, keyword);
          (6, 7, None);
          (7, 11, variable);
          (11, 12, None);
          (12, 14, keyword);
        ] );
      ( "\tport (CLK : in bit; N : in integer); -- standard declaration",
        [
          (0, 1, None);
          (1, 5, keyword);
          (5, 6, None);
          (6, 7, None);
          (7, 10, variable);
          (10, 11, None);
          (11, 12, None);
          (12, 13, None);
          (13, 15, keyword);
          (15, 16, None);
          (16, 19, variable);
          (19, 20, None);
          (20, 21, None);
          (21, 22, variable);
          (22, 23, None);
          (23, 24, None);
          (24, 25, None);
          (25, 27, keyword);
          (27, 28, None);
          (28, 35, variable);
          (35, 36, None);
          (36, 37, None);
          (37, 38, None);
          (38, 61, comment);
        ] );
      ( "  Q <= not CLK;",
        [
          (0, 2, None);
          (2, 3, variable);
          (3, 4, None);
          (4, 6, operator);
          (6, 7, None);
          (7, 10, variable);
          (10, 11, None);
          (11, 14, variable);
          (14, 15, None);
        ] );
      ( "null NULL Null nUlL; a$B $arg_1 `ifdef$OK $`",
        [
          (0, 4, keyword);
          (4, 5, None);
          (5, 9, keyword);
          (9, 10, None);
          (10, 14, keyword);
          (14, 15, None);
          (15, 19, keyword);
          (19, 20, None);
          (20, 21, None);
          (21, 24, variable);
          (24, 25, None);
          (25, 31, meta);
          (31, 32, None);
          (32, 41, meta);
          (41, 42, None);
          (42, 43, meta);
          (43, 44, meta);
        ] );
      ( "10.1e-2 16#FF# 7'event 42_name$money +--x -- comment",
        [
          (0, 5, number);
          (5, 6, operator);
          (6, 7, number);
          (7, 8, None);
          (8, 10, number);
          (10, 11, operator);
          (11, 13, variable);
          (13, 14, operator);
          (14, 15, None);
          (15, 22, number);
          (22, 23, None);
          (23, 30, number);
          (30, 36, meta);
          (36, 37, None);
          (37, 40, operator);
          (40, 41, variable);
          (41, 42, None);
          (42, 52, comment);
        ] );
      ( "\"a\\\" b \"c--\" 'd' 'unterminated",
        [
          (0, 4, double);
          (4, 5, None);
          (5, 6, variable);
          (6, 7, None);
          (7, 12, double);
          (12, 13, None);
          (13, 16, single);
          (16, 17, None);
          (17, 30, single);
        ] );
      ("\"unterminated", [ (0, 13, double) ]);
      ( "  end ; . , : [ ] ( ) { }",
        [
          (0, 2, None);
          (2, 5, keyword);
          (5, 6, None);
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
          (9, 10, None);
          (10, 11, None);
          (11, 12, None);
          (12, 13, None);
          (13, 14, None);
          (14, 15, None);
          (15, 16, None);
          (16, 17, None);
          (17, 18, None);
          (18, 19, None);
          (19, 20, None);
          (20, 21, None);
          (21, 22, None);
          (22, 23, None);
          (23, 24, None);
          (24, 25, None);
        ] );
    ];
  let utf16 =
    Mode.Text.concat
      [
        text "\u{a0}éabc 😀end Ω_for ";
        Mode.Text.from_code_point 0xd800;
        text "xyz x";
        Mode.Text.from_code_point 0xdc00;
        text "Z";
      ]
  in
  tokens "supplementary characters and lone surrogates" ~unit_width:2 state
    utf16
    [
      (0, 1, None);
      (1, 5, variable);
      (5, 6, None);
      (6, 7, variable);
      (7, 11, variable);
      (11, 12, None);
      (12, 17, variable);
      (17, 18, None);
      (18, 22, variable);
      (22, 23, None);
      (23, 24, variable);
      (24, 26, variable);
    ]

let delimiters () =
  let state = mode.start_state 3 in
  indent "top uses initial and current unit widths" state ~unit_width:5
    [ ("", 2); ("}", 2) ];
  List.iter
    (fun (source, expected, indents) ->
      tokens source ~unit_width:3 state (text source) expected;
      indent source state ~unit_width:3 indents)
    [
      ("root;", [ (0, 4, variable); (4, 5, None) ], [ ("x", 0) ]);
      ("\t(", [ (0, 1, None); (1, 2, None) ], [ ("x", 7); (")", 4) ]);
      ( " \t-- comment",
        [ (0, 2, None); (2, 12, comment) ],
        [ ("x", 7); (")", 4) ] );
      ("", [], [ ("x", 7); (")", 4) ]);
      ("\t  foo", [ (0, 3, None); (3, 6, variable) ], [ ("x", 7); (")", 4) ]);
      ("\t)", [ (0, 1, None); (1, 2, None) ], [ ("x", 0) ]);
      ( "([x",
        [ (0, 1, None); (1, 2, None); (2, 3, variable) ],
        [ ("x", 2); ("]", 1) ] );
      ("]", [ (0, 1, None) ], [ ("x", 1); (")", 0) ]);
      (")", [ (0, 1, None) ], [ ("x", 0) ]);
      ("{[", [ (0, 1, None); (1, 2, None) ], [ ("x", 3); ("]", 0) ]);
      ("]", [ (0, 1, None) ], [ ("x", 1); ("}", 0); (" }", 1) ]);
      ("    if", [ (0, 4, None); (4, 6, keyword) ], [ ("x", 7); ("{", 4) ]);
      ( "  end:",
        [ (0, 2, None); (2, 5, keyword); (5, 6, None) ],
        [ ("x", 7); ("{", 4) ] );
      ("  x", [ (0, 2, None); (2, 3, variable) ], [ ("x", 7) ]);
      ("}", [ (0, 1, None) ], [ ("x", 0) ]);
      ( "} else;",
        [ (0, 1, None); (1, 2, None); (2, 6, keyword); (6, 7, None) ],
        [ ("x", 0) ] );
    ]

let blocks () =
  let state = mode.start_state 2 in
  tokens "begin curly context" ~unit_width:2 state (text "outer {")
    [ (0, 5, variable); (5, 6, None); (6, 7, None) ];
  tokens "begin a statement" ~unit_width:2 state (text "  x")
    [ (0, 2, None); (2, 3, variable) ];
  List.iter
    (fun (word, expected) ->
      let copy = mode.copy_state state in
      let source = "    " ^ word in
      tokens source ~unit_width:2 copy (text source)
        [ (0, 4, None); (4, String.length source, keyword) ];
      indent source copy ~unit_width:2 [ ("x", expected) ])
    [
      ("if", 6);
      ("iF", 4);
      ("IF", 6);
      ("If", 6);
      ("eLsIf", 4);
      ("ELSIF", 6);
      ("elsif", 6);
      ("Elsif", 6);
    ]

let copy_state () =
  let state = mode.start_state 2 in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (text "  (name)") in
  ignore (token state stream);
  ignore (token state stream);
  let snapshot = mode.copy_state state in
  indent "pending opener" snapshot ~unit_width:2 [ ("name", 4); (")", 2) ];
  ignore (token state stream);
  indent "aligned opener" state ~unit_width:2 [ ("name", 3); (")", 2) ];
  indent "shared aligned opener" snapshot ~unit_width:2
    [ ("name", 3); (")", 2) ];
  ignore (token state stream);
  indent "closed opener" state ~unit_width:2 [ ("name", 0) ];
  indent "copy retains its opener" snapshot ~unit_width:2
    [ ("name", 3); (")", 2) ];
  tokens "resume copy on a new line" ~unit_width:2 snapshot (text ")")
    [ (0, 1, None) ];
  indent "closed copy" snapshot ~unit_width:2 [ ("name", 0) ]

let metadata () =
  assert (mode.name = "vhdl");
  assert mode.merge_tokens;
  let data = get "language data" mode.language_data in
  let comments = get "comment tokens" (value Mode.comment_tokens data) in
  assert (comments.line = Some "--" && comments.block = None);
  assert (value Mode.electric_input data = None);
  let predicate = get "indent-on-input" (value Mode.indent_on_input data) in
  List.iter
    (fun (input, expected) ->
      if predicate (text input) <> expected then
        failwith (Printf.sprintf "Unexpected indent-on-input for %S" input))
    [
      ("", false);
      ("{", true);
      ("}", true);
      ("\t {", true);
      ("\u{2028}}", true);
      ("\u{85}{", false);
      ("\u{feff}}", true);
      (" { ", false);
      ("{\n", false);
      ("[", false);
      ("{{", false);
      ("\u{180e}}", false);
    ]

let () =
  lexical ();
  delimiters ();
  blocks ();
  copy_state ();
  metadata ()
