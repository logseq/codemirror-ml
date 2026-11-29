module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let rec metadata : type a. a Key.t -> Mode.metadata -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (candidate, value) :: rest -> (
      match Key.equal key candidate with
      | Some Key.Refl -> Some value
      | None -> metadata key rest)

let data (mode : _ Mode.t) = Option.value ~default:[] mode.language_data

let stream unit_width line =
  Stream.create ~tab_size:4 ~indent_unit:unit_width (Mode.text line)

let tokens (mode : _ Mode.t) state stream =
  let rec loop zero_width acc =
    if Stream.eol stream then List.rev acc
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let width = Stream.pos stream - start in
      if width < 0 || zero_width = 10 then
        failwith (Printf.sprintf "%s: tokenizer stalled at %d" mode.name start);
      loop (if width = 0 then zero_width + 1 else 0) ((width, style) :: acc)
  in
  loop 0 []

let describe tokens =
  List.map
    (fun (width, style) ->
      Printf.sprintf "%d:%s" width (Option.value ~default:"_" style))
    tokens
  |> String.concat " "

let run label (mode : _ Mode.t) unit_width lines =
  let state = mode.start_state unit_width in
  List.iter
    (fun (line, expected_indent, expected_tokens) ->
      let actual_indent = mode.indent state (Mode.text line) ~unit_width in
      if actual_indent <> expected_indent then
        failwith
          (Printf.sprintf "%s: unexpected indentation before %S" label line);
      if line = "" then mode.blank_line state unit_width;
      let actual_tokens = tokens mode state (stream unit_width line) in
      if actual_tokens <> expected_tokens then
        failwith
          (Printf.sprintf "%s %S\nexpected: %s\nactual:   %s" label line
             (describe expected_tokens) (describe actual_tokens)))
    lines

let check_data (mode : _ Mode.t) ?line ?block ?brackets ?completion () =
  let actual = data mode in
  let comments =
    let block =
      Option.map (fun (open_, close) -> Mode.{ open_; close }) block
    in
    if line = None && block = None then None else Some Mode.{ line; block }
  in
  assert (metadata Mode.comment_tokens actual = comments);
  assert (metadata Mode.close_brackets actual = brackets);
  let fingerprint =
    Option.map
      (fun words ->
        ( List.length words,
          Digest.to_hex (Digest.string (String.concat "\x1f" words)) ))
      (metadata Mode.autocomplete actual)
  in
  assert (fingerprint = completion);
  assert (metadata Mode.electric_input actual = None);
  assert (metadata Mode.indent_on_input actual = None);
  assert (metadata Data.word_chars actual = None)

let check_copy (mode : _ Mode.t) ~prefix ~diverge ~probe =
  let replay () =
    let state = mode.start_state 2 in
    List.iter (fun line -> ignore (tokens mode state (stream 2 line))) prefix;
    state
  in
  let control = replay () in
  let want_indent = mode.indent control (Mode.text probe) ~unit_width:2 in
  let want_tokens = tokens mode control (stream 2 probe) in
  let state = replay () in
  let copy = mode.copy_state state in
  List.iter (fun line -> ignore (tokens mode state (stream 2 line))) diverge;
  assert (mode.indent copy (Mode.text probe) ~unit_width:2 = want_indent);
  assert (tokens mode copy (stream 2 probe) = want_tokens)

let check_indent_copy (mode : _ Mode.t) =
  let state = mode.start_state 2 and input = stream 2 "(custom value (next" in
  let step state input =
    Stream.set_start input (Stream.pos input);
    ignore (mode.token input state)
  in
  step state input;
  step state input;
  let copy = mode.copy_state state in
  let indent state = mode.indent state Mode.Text.empty ~unit_width:2 in
  let check original copied =
    assert ((indent state, indent copy) = (Some original, Some copied))
  in
  (* Sequence recorded from StreamLanguage.define(mode).streamParser. *)
  check 1 1;
  step state input;
  step state input;
  check 8 8;
  step state input;
  step state input;
  step state input;
  check 15 8;
  step copy (stream 2 ")");
  check 15 0
