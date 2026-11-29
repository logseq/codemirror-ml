module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key
module Fixtures = Haxe_fixtures

let check_equal label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let make_stream width = Stream.create ~tab_size:4 ~indent_unit:width

let next (parser : _ Mode.t) cursor state =
  Stream.set_start cursor (Stream.pos cursor);
  let style = parser.token cursor state in
  if Stream.pos cursor <= Stream.start cursor then
    failwith (parser.name ^ ": token did not advance");
  if style = Some "" then
    failwith (parser.name ^ ": upstream uses an absent style here");
  Printf.sprintf "%d:%s" (Stream.pos cursor) (Option.value ~default:"" style)

let read parser cursor state =
  let rec loop rev =
    if Stream.eol cursor then String.concat " " (List.rev rev)
    else loop (next parser cursor state :: rev)
  in
  loop []

let text = function
  | Fixtures.Text raw -> Mode.text raw
  | Fixtures.Units units -> (
      match Text.of_code_units units with
      | Ok text -> text
      | Error _ -> failwith "invalid fixture code units")

let trim_start text =
  let length = Text.length text in
  let rec loop pos =
    if pos < length && Stream.is_whitespace_code_unit (Text.get text pos) then
      loop (pos + 1)
    else Text.sub text pos (length - pos)
  in
  loop 0

let check_fixtures (parser : _ Mode.t) fixtures =
  List.iter
    (fun (label, width, lines) ->
      let state = parser.start_state width in
      List.iteri
        (fun index (input, expected_indent, expected_tokens) ->
          let line = text input in
          let label =
            Printf.sprintf "%s / %s line %d" parser.name label (index + 1)
          in
          let indent =
            parser.indent state (trim_start line) ~unit_width:width
          in
          (if indent <> expected_indent then
             let show = function
               | None -> "none"
               | Some width -> string_of_int width
             in
             check_equal (label ^ " indentation") (show expected_indent)
               (show indent));
          if Text.length line = 0 then parser.blank_line state width;
          check_equal (label ^ " tokens") expected_tokens
            (read parser (make_stream width line) state))
        lines)
    fixtures

let check_fork (parser : _ Mode.t) (prefix, original, copied) =
  let state = parser.start_state 2 in
  let scan state line = read parser (make_stream 2 (Mode.text line)) state in
  List.iter (fun line -> ignore (scan state line)) prefix;
  let snapshot = parser.copy_state state in
  let check state =
    List.iter (fun (line, expected) ->
        check_equal
          (parser.name ^ " state copy / " ^ line)
          expected (scan state line))
  in
  check state original;
  check snapshot copied

let check_shared_alignment (parser : _ Mode.t) =
  let state = parser.start_state 2 in
  let cursor = make_stream 2 (Mode.text "  var a = call(x, ") in
  while Stream.pos cursor < 15 do
    ignore (next parser cursor state)
  done;
  let snapshot = parser.copy_state state in
  let indent () = parser.indent snapshot (Mode.text "y") ~unit_width:2 in
  let before = indent () in
  ignore (read parser cursor state);
  let after = indent () in
  let expected_before, expected_after = Fixtures.copied_alignment in
  if (before, after) <> (Some expected_before, Some expected_after) then
    failwith "Haxe copy must share the pinned default alignment behavior"

let get (type a) (key : a Data.key) data : a option =
  let find (Data.Value (other, value)) : a option =
    match Key.equal key other with Some Key.Refl -> Some value | None -> None
  in
  List.find_map find data

let check_data (parser : _ Mode.t) name comments =
  check_equal "mode name" name parser.name;
  if not parser.merge_tokens then failwith (name ^ ": token merging is disabled");
  let data = Option.get parser.language_data in
  if get Mode.comment_tokens data <> Some comments then
    failwith (name ^ ": comment metadata mismatch");
  if Option.is_some (get Mode.electric_input data) then
    failwith (name ^ ": unexpected electric input");
  data

let () =
  let haxe_data =
    check_data Legacy.Haxe.haxe "haxe"
      { line = Some "//"; block = Some { open_ = "/*"; close = "*/" } }
  in
  let hxml_data =
    check_data Legacy.Haxe.hxml "hxml" { line = Some "#"; block = None }
  in
  if Option.is_some (get Mode.indent_on_input hxml_data) then
    failwith "unexpected HXML indent-on-input";
  let indent_on_input = Option.get (get Mode.indent_on_input haxe_data) in
  List.iter
    (fun (text, expected) ->
      if indent_on_input (Mode.text text) <> expected then
        failwith (Printf.sprintf "Haxe indent-on-input mismatch for %S" text))
    [
      ("{", true);
      ("\t\xC2\xA0}", true);
      (" { ", false);
      ("{\n", false);
      ("x}", false);
      ("{}", false);
      ("", false);
    ];
  check_fixtures Legacy.Haxe.haxe Fixtures.haxe;
  check_fixtures Legacy.Haxe.hxml Fixtures.hxml;
  check_fork Legacy.Haxe.haxe Fixtures.haxe_fork;
  check_fork Legacy.Haxe.hxml Fixtures.hxml_fork;
  check_shared_alignment Legacy.Haxe.haxe;
  print_endline "Legacy Haxe and HXML: upstream fixtures passed"
