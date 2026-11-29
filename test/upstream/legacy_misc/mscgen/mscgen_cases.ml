(* Traces generated with @codemirror/legacy-modes 6.5.5 and StringStream 6.0.0.
   Every position is the exclusive UTF-16 end offset of one tokenizer call. *)

module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let get_data : type a. a Key.t -> Data.value -> a option =
 fun key (Data.Value (other, value)) ->
  match Key.equal key other with Some Key.Refl -> Some value | None -> None

let trace (mode : _ Mode.t) state input =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text input) in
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

let check mode state (input, expected) =
  let actual = trace mode state input in
  if actual <> expected then
    failwith
      (Printf.sprintf "%S\nExpected: %s\nActual:   %s" input expected actual)

let mscgen_cases =
  [
    ( "MSC { hscale=on, WIDTH=off; x- -X -> <-> <<=>> ||| ... :: <:>; }",
      "3:keyword 4 5:bracket 6 12:keyword 13:operator 15:variable 16 17 \
       22:keyword 23:operator 26:variable 27 28 30:keyword 31 33:keyword 34 \
       36:keyword 37 40:keyword 41 46:keyword 47 50:keyword 51 54:keyword 55 \
       57:keyword 58 61:keyword 62 63 64:bracket" );
    ( "wordwrapentities watermark notebox msc123 msc! Mscgen trueLY 𐀀note",
      "1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 \
       28 29 30 31 34:keyword 35 36 37 38 39 40 41 42 45:keyword 46 47 48 49 \
       50 51 52 53 54 58:variable 59 60 61 62 63 67:keyword" );
    ( "[Label idurl id arclinecolour arcskip title Width]",
      "1:bracket 6:attribute 7 12:attribute 13 15:attribute 16 29:attribute 30 \
       37:attribute 38 39 40 41 42 43 44 49:keyword 50:bracket" );
    ( "x [unknown [textcolour] textcolour ]",
      "1 2 3:bracket 4 5 6 7 8 9 10 11 12 22:attribute 23:bracket 24 25 26 27 \
       28 29 30 31 32 33 34 35 36" );
    ("// trailing [label]", "19:comment");
    ("# whole line", "12:comment");
    ( "/* comment */msc # after",
      "11:comment 13:comment 16:keyword 17 24:comment" );
    ("/* one*two */ msc", "6:comment 17:comment");
    ("{ still a comment */ }", "1:bracket 20:comment 21 22:bracket");
    ( "\"with \\\"quoted\\\" words\" label",
      "22:string 23:string 24 25 26 27 28 29" );
    ("\"continued", "10:string");
    ("}end\" off", "1:bracket 5:string 6 9:variable");
  ]

let msgenny_cases =
  [
    ( "msc xu width WATERMARK autoMobile auto ON [label] { note else exc -x -> }",
      "1 2 3 4 5 6 7 12:keyword 13 22:keyword 23 27:variable 28 29 30 31 32 33 \
       34 38:variable 39 41:variable 42 43 44 45 46 47 48 49 50 51:bracket 52 \
       56:keyword 57 61:keyword 62 65:keyword 66 68:keyword 69 71:keyword 72 \
       73:bracket" );
    ( "ref alt consider loop; // heading",
      "3:keyword 4 7:keyword 8 16:keyword 17 21:keyword 22 23 33:comment" );
    ("/* body*/x", "7:comment 9:comment 10");
    ("\"💡\" width", "3:string 4:string 5 10:keyword");
  ]

let xu_cases =
  [
    ( "MSC xu XUBreak watermark automatic activation [title activate \
       deactivate activation LABEL] activation",
      "3:keyword 4 6:keyword 7 8 9 14:keyword 15 24:keyword 25 29:variable 30 \
       31 32 33 34 35 36 37 38 39 40 41 42 43 45:variable 46 47:bracket \
       52:attribute 53 61:attribute 62 72:attribute 73 83:attribute 84 \
       89:attribute 90:bracket 91 92 93 94 95 96 97 98 99 101:variable" );
    ("[", "1:bracket");
    ("[TITLE] }", "1 6:attribute 7:bracket 8 9:bracket");
    ("/**/ [id]", "2:comment 4:comment 5 6:bracket 8:attribute 9:bracket");
  ]

let run (mode : _ Mode.t) cases =
  assert (mode.name = "mscgen" && mode.merge_tokens);
  assert (mode.indent (mode.start_state 2) Mode.Text.empty ~unit_width:2 = None);
  let data = Option.get mode.language_data in
  assert (List.length data = 1);
  assert (
    List.find_map (get_data Mode.comment_tokens) data
    = Some { Mode.line = Some "#"; block = Some { open_ = "/*"; close = "*/" } });
  List.iter (check mode (mode.start_state 2)) cases

let () =
  let open Legacy.Mscgen in
  run mscgen mscgen_cases;
  run msgenny msgenny_cases;
  run xu xu_cases;

  let state = mscgen.start_state 2 in
  check mscgen state ("/*", "2:comment");
  let saved = mscgen.copy_state state in
  check mscgen state ("*/", "2:comment");
  check mscgen saved ("end */on", "6:comment 8:variable");
  check mscgen state ("\"", "1:string");
  let saved = mscgen.copy_state state in
  check mscgen state ("\"", "1:string");
  check mscgen saved ("end\"on", "4:string 6:variable");

  (* The attribute-list bit is in the upstream dialect closure. A fresh or
     copied state observes updates from any other state of that dialect. *)
  check mscgen state ("[", "1:bracket");
  let saved = mscgen.copy_state state in
  check xu (xu.start_state 2) ("label]", "1 2 3 4 5 6");
  check mscgen (mscgen.start_state 2) ("label]", "5:attribute 6:bracket");
  check mscgen saved ("label]", "1 2 3 4 5 6")
