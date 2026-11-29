open Codemirror_ml_legacy_modes
open Stex_fixtures
module Stream = Mode.Stream
module Editor_state = Codemirror_ml_state.Editor_state
module Typed_key = Codemirror_ml_state.Typed_key

let text = function
  | Utf8 input -> Mode.text input
  | Units values -> Result.get_ok (Mode.Text.of_code_units values)

let show_token (pos, style) =
  Printf.sprintf "(%d, %s)" pos
    (match style with
    | None -> "None"
    | Some value -> Printf.sprintf "%S" value)

let check_tokens name step expected actual =
  if expected <> actual then
    let show tokens = String.concat "; " (List.map show_token tokens) in
    failwith
      (Printf.sprintf "%s, step %d: expected [%s], got [%s]" name step
         (show expected) (show actual))

let check_metadata (mode : _ Mode.t) =
  let values = Option.get mode.language_data in
  match values with
  | [ Editor_state.Language_data.Value (key, value) ] -> (
      match Typed_key.equal Mode.comment_tokens key with
      | Some Typed_key.Refl ->
          if value <> { Mode.line = Some line_comment; block = None } then
            failwith "Unexpected comment delimiters"
      | None -> failwith "Unexpected language data key")
  | _ ->
      failwith "Expected only comment metadata, with no electric or indent data"

let verify (label, which, steps) =
  let mode = match which with Text -> Stex.stex | Math -> Stex.stex_math in
  if mode.name <> name || mode.merge_tokens <> merge_tokens then
    failwith ("Unexpected stream parser options: " ^ label);
  check_metadata mode;
  let states = Hashtbl.create 3 in
  Hashtbl.add states 0 (mode.start_state 2);
  let find = Hashtbl.find states in
  let stream input = Stream.create ~tab_size:4 ~indent_unit:2 (text input) in
  let read state stream =
    let style = mode.token stream state in
    (Stream.pos stream, style)
  in
  let rec tokenize state stream tokens =
    if Stream.eol stream then List.rev tokens
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let ((stop, _) as token) = read state stream in
      if stop <= start then failwith ("Token did not advance: " ^ label);
      tokenize state stream (token :: tokens)
  in
  List.iteri
    (fun index -> function
      | Blank id -> mode.blank_line (find id) 2
      | Copy (source, target) ->
          Hashtbl.replace states target (mode.copy_state (find source))
      | Indent (id, input, expected) ->
          if mode.indent (find id) (text input) ~unit_width:2 <> expected then
            failwith
              (Printf.sprintf "%s, step %d: unexpected indent" label index)
      | Token (id, input, start, pos, expected) ->
          let stream = stream input in
          Stream.set_start stream start;
          Stream.set_pos stream pos;
          check_tokens label index [ expected ] [ read (find id) stream ]
      | Line (id, input, expected) ->
          check_tokens label index expected
            (tokenize (find id) (stream input) []))
    steps

let () = List.iter verify cases
