module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let mode = Legacy.Erlang.erlang
let indent_unit = 2

let scan ~case ~tab_size ?override_indent state text =
  let stream = Stream.create ?override_indent ~tab_size ~indent_unit text in
  let rec loop tokens =
    if Stream.eol stream then List.rev tokens
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if stop <= start then
        failwith (Printf.sprintf "%s: token at %d did not advance" case start);
      loop ((stop, Option.value style ~default:"-") :: tokens)
  in
  loop []

let show_tokens tokens =
  tokens
  |> List.map (fun (stop, style) -> Printf.sprintf "%d:%s" stop style)
  |> String.concat " "

let show_indent = function None -> "null" | Some n -> string_of_int n

let check_rows ~case ~tab_size ?override_indent state rows =
  List.iteri
    (fun i (line, expected_tokens, indents) ->
      let case = Printf.sprintf "%s line %d" case (i + 1) in
      if Mode.Text.length line = 0 then mode.blank_line state indent_unit;
      let actual =
        scan ~case ~tab_size ?override_indent state line |> show_tokens
      in
      if actual <> expected_tokens then
        failwith
          (Printf.sprintf "%s: expected tokens %s, got %s" case expected_tokens
             actual);
      List.iter
        (fun (after, expected) ->
          let actual =
            mode.indent state (Mode.text after) ~unit_width:indent_unit
          in
          if actual <> expected then
            failwith
              (Printf.sprintf "%s: indent before %S expected %s, got %s" case
                 after (show_indent expected) (show_indent actual)))
        indents)
    rows

let check_metadata () =
  assert (mode.name = "erlang");
  assert mode.merge_tokens;
  match mode.language_data with
  | Some [ Data.Value (key, value) ] -> (
      match Key.equal key Mode.comment_tokens with
      | Some Key.Refl -> assert (value.line = Some "%" && value.block = None)
      | None -> failwith "expected commentTokens language data")
  | _ -> failwith "expected only commentTokens language data"

let () =
  List.iter
    (fun (case, tab_size, override_indent, prefix, branches) ->
      let state = mode.start_state indent_unit in
      let check = check_rows ~case ~tab_size ?override_indent in
      check state prefix;
      match branches with
      | [] -> ()
      | first :: rest ->
          (* Save siblings before advancing the original state. *)
          let copies =
            List.map (fun rows -> (mode.copy_state state, rows)) rest
          in
          check state first;
          List.iter (fun (copy, rows) -> check copy rows) copies)
    Erlang_fixtures.cases;
  check_metadata ()
