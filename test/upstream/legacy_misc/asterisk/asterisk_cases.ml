(* Token traces from upstream legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7
   with @codemirror/streamparser 6.0.0. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module State = Codemirror_ml_state.Editor_state
module Key = Codemirror_ml_state.Typed_key

let mode = Asterisk.asterisk
let text value = Result.get_ok (Text.of_utf8 value)

let check_line label state (line, expected) =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  if Stream.eol stream then mode.blank_line state 2;
  let rec check = function
    | [] -> if not (Stream.eol stream) then failwith (label ^ ": extra tokens")
    | (stop, style) :: rest ->
        let start = Stream.pos stream in
        if Stream.eol stream then failwith (label ^ ": missing tokens");
        Stream.set_start stream start;
        let actual_style = mode.token stream state in
        let actual_stop = Stream.pos stream in
        let expected_style = if style = "" then None else Some style in
        if (actual_stop, actual_style) <> (stop, expected_style) then
          failwith
            (let show = Option.fold ~none:"None" ~some:(Printf.sprintf "%S") in
             Printf.sprintf "%s at %d: expected %d %s, got %d %s" label start
               stop (show expected_style) actual_stop (show actual_style));
        check rest
  in
  check expected

let check_text_line label state (line, expected) =
  check_line (label ^ ": " ^ line) state (text line, expected)

let check_document label lines =
  let state = mode.start_state 2 in
  List.iter (check_text_line label state) lines

let token_traces () =
  check_document "dialplan"
    [
      ("[office] ; welcome", [ (8, "header"); (9, ""); (18, "comment") ]);
      ( "exten => _X.,1,Dial(${EXTEN},20)",
        [
          (5, "atom");
          (6, "");
          (8, "strong");
          (9, "");
          (12, "tag");
          (14, "number");
          (15, "");
          (19, "def");
          (20, "");
          (28, "variableName.special");
          (31, "");
          (32, "");
        ] );
      ( "same = n,NoOp(\"hello\")",
        [
          (4, "atom");
          (5, "");
          (6, "strong");
          (7, "");
          (8, "tag");
          (9, "");
          (13, "def");
          (14, "");
          (20, "string");
          (21, "string");
          (22, "");
        ] );
      ( "include => common,other ; inline",
        [ (7, "atom"); (8, ""); (10, "strong"); (11, ""); (32, "tag") ] );
      ( "ignorepat = 9",
        [ (9, "atom"); (10, ""); (11, "strong"); (12, ""); (13, "tag") ] );
      ( "switch => Realtime",
        [ (6, "atom"); (7, ""); (9, "strong"); (10, ""); (18, "tag") ] );
      ("#include dialplan.conf", [ (22, "strong") ]);
      ("#exec get-config", [ (16, "strong") ]);
      ("#Include fallback", [ (8, ""); (9, ""); (17, "") ]);
      ( "EXTEN extenX exten = 7,1,Unknown()",
        [
          (5, "");
          (6, "");
          (12, "");
          (13, "");
          (18, "atom");
          (19, "");
          (20, "strong");
          (21, "");
          (22, "tag");
          (24, "number");
          (25, "");
          (32, "");
          (33, "");
          (34, "");
        ] );
    ];
  check_document "comments"
    [
      (";--- [not a block]", [ (18, "comment") ]);
      (";-- open", [ (3, "comment"); (4, ""); (8, "comment") ]);
      ("", []);
      ("\t  ", [ (3, "") ]);
      (" \tcontinued --;[resumed]", [ (2, ""); (15, "comment"); (24, "header") ]);
      (";--", [ (3, "comment") ]);
      ("--;; trailing", [ (3, "comment"); (13, "comment") ]);
      ( ";-- immediate --;same => n,Hangup",
        [
          (3, "comment");
          (4, "");
          (17, "comment");
          (21, "atom");
          (22, "");
          (24, "strong");
          (25, "");
          (26, "tag");
          (27, "");
          (33, "def");
        ] );
    ];
  check_document "delimiters"
    [
      ( "\"one\" 'two' $ plain",
        [
          (4, "string");
          (5, "string");
          (6, "");
          (10, "string.special");
          (11, "string.special");
          (12, "");
          (13, "");
          (14, "");
          (19, "");
        ] );
      ("\"unclosed", [ (1, "string"); (9, "") ]);
      ("'unclosed", [ (1, "string.special"); (9, "") ]);
      ( "[no [closing [here",
        [
          (1, "header");
          (3, "");
          (4, "");
          (5, "header");
          (12, "");
          (13, "");
          (14, "header");
          (18, "");
        ] );
      ( "${A} ${b ${c",
        [
          (4, "variableName.special");
          (5, "");
          (6, "variableName.special");
          (8, "");
          (9, "");
          (10, "variableName.special");
          (12, "");
        ] );
      ( "[recovered] ${again}",
        [ (11, "header"); (12, ""); (20, "variableName.special") ] );
    ];
  let odd_utf16 =
    Result.get_ok
      (Text.of_code_units
         [|
           0x00a0;
           0xd83d;
           0xde03;
           119;
           111;
           114;
           100;
           32;
           0xd800;
           110;
           101;
           120;
           116;
           0x2028;
           36;
           123;
           0xdc00;
           125;
         |])
  in
  check_line "UTF-16" (mode.start_state 2)
    ( odd_utf16,
      [
        (1, "");
        (2, "");
        (7, "");
        (8, "");
        (13, "");
        (14, "");
        (18, "variableName.special");
      ] );
  check_document "extension phases"
    [
      ("same -> invalid ; still error", [ (4, "atom"); (5, ""); (29, "error") ]);
      ("include invalid", [ (7, "atom"); (8, ""); (15, "error") ]);
      ( "exten => special,1,Dial()",
        [ (5, "atom"); (6, ""); (8, "strong"); (9, ""); (25, "tag") ] );
      ("hello", [ (5, "") ]);
      ("exten", [ (5, "atom") ]);
      ("", []);
      ("\u{feff}=>", [ (1, ""); (3, "strong") ]);
      (",1,ANSWER", [ (0, "tag"); (2, "number"); (3, ""); (9, "def") ]);
      ( "exten => 1,1,,NoOp",
        [
          (5, "atom");
          (6, "");
          (8, "strong");
          (9, "");
          (10, "tag");
          (12, "number");
          (18, "");
        ] );
      ( "exten => 2,2,!ex",
        [
          (5, "atom");
          (6, "");
          (8, "strong");
          (9, "");
          (10, "tag");
          (12, "number");
          (13, "");
          (13, "");
          (16, "");
        ] );
      ( "same => n,KKelvin",
        [
          (4, "atom");
          (5, "");
          (7, "strong");
          (8, "");
          (9, "tag");
          (10, "");
          (10, "");
          (17, "");
        ] );
      ("switch =tail", [ (6, "atom"); (7, ""); (12, "error") ]);
      ( "exten => 3,3,VoiceMailMain",
        [ (5, "atom"); (6, ""); (8, "strong"); (9, ""); (26, "tag") ] );
    ];
  check_document "application continuation"
    [
      ( "same => ,Wait",
        [
          (4, "atom");
          (5, "");
          (7, "strong");
          (8, "");
          (8, "tag");
          (9, "");
          (13, "def");
        ] );
      ( "exten => A,1,",
        [
          (5, "atom");
          (6, "");
          (8, "strong");
          (9, "");
          (10, "tag");
          (12, "number");
          (13, "");
        ] );
      ("   ", [ (3, "") ]);
      ("Dial", [ (4, "def") ]);
    ]

let copy_state () =
  let original = mode.start_state 2 in
  let check state = check_text_line "checkpoint copy" state in
  check original ("same", [ (4, "atom") ]);
  let extension = mode.copy_state original in
  check original ("oops", [ (4, "error") ]);
  check original (";--", [ (3, "comment") ]);
  check extension
    ("=> n,Wait", [ (2, "strong"); (3, ""); (4, "tag"); (5, ""); (9, "def") ]);
  let comment = mode.copy_state original in
  check original ("--; [outside]", [ (3, "comment"); (4, ""); (13, "header") ]);
  check comment ("[still a comment]", [ (17, "comment") ]);
  check comment
    ( "--; exten => n,Hangup",
      [
        (3, "comment");
        (4, "");
        (9, "atom");
        (10, "");
        (12, "strong");
        (13, "");
        (14, "tag");
        (15, "");
        (21, "def");
      ] )

let metadata () =
  let check_comments : type a. a Key.t -> a -> unit =
   fun key value ->
    match Key.equal key Mode.comment_tokens with
    | Some Key.Refl
      when value
           = {
               Mode.line = Some ";";
               block = Some { open_ = ";--"; close = "--;" };
             } ->
        ()
    | _ -> failwith "expected only typed line and block comment metadata"
  in
  (match mode.language_data with
  | Some [ State.Language_data.Value (key, value) ] -> check_comments key value
  | _ -> failwith "expected only comment metadata");
  if mode.name <> "asterisk" || not mode.merge_tokens then
    failwith "mode name and merge defaults";
  let state = mode.start_state 4 in
  check_text_line "indent context" state (";--", [ (3, "comment") ]);
  if mode.indent state (text "    [next]") ~unit_width:4 <> None then
    failwith "Asterisk supplies no indentation override"

let () =
  token_traces ();
  copy_state ();
  metadata ();
  print_endline "Asterisk upstream mode checks passed"
