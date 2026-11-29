open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

type line = {
  input : string;
  indents : (string * int option) list;
  tokens : (int * int * string option) list;
}

let make_stream text = Stream.create ~tab_size:4 ~indent_unit:2 text

let read_line label (mode : _ Mode.t) state text =
  let stream = make_stream text in
  if Stream.eol stream then mode.blank_line state 2;
  let rec read stalls result =
    if Stream.eol stream then List.rev result
    else if stalls >= 10 then failwith (label ^ " made no progress")
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      let stalls = if start = stop then stalls + 1 else 0 in
      read stalls ((start, stop, style) :: result)
  in
  read 0 []

let rendering spans =
  String.concat " "
    (List.map
       (fun (start, stop, style) ->
         Printf.sprintf "%d-%d:%s" start stop (Option.value ~default:"_" style))
       spans)

let check_lines label (mode : _ Mode.t) lines =
  let state = mode.start_state 2 in
  List.iteri
    (fun index { input; indents; tokens } ->
      let label = Printf.sprintf "%s line %d (%s)" label (index + 1) input in
      List.iter
        (fun (text_after, expected) ->
          let actual = mode.indent state (Mode.text text_after) ~unit_width:2 in
          if actual <> expected then
            failwith (Printf.sprintf "%s indentation for %S" label text_after))
        indents;
      let actual = read_line label mode state (Mode.text input) in
      if actual <> tokens then
        failwith
          (Printf.sprintf "%s: expected %s, got %s" label (rendering tokens)
             (rendering actual)))
    lines

let metadata (type a) (key : a Key.t) (mode : _ Mode.t) : a option =
  let rec lookup : Mode.metadata -> a option = function
    | [] -> None
    | Data.Value (candidate, value) :: rest -> (
        match Key.equal key candidate with
        | Some Key.Refl -> Some value
        | None -> lookup rest)
  in
  Option.bind mode.language_data lookup

let check_metadata (mode : _ Mode.t) ~name ?line ?block ?electric () =
  if mode.name <> name || not mode.merge_tokens then
    failwith (name ^ " mode options");
  let expected_comments =
    match (line, block) with
    | None, None -> None
    | _ ->
        let block =
          Option.map (fun (open_, close) -> Mode.{ open_; close }) block
        in
        Some Mode.{ line; block }
  in
  if metadata Mode.comment_tokens mode <> expected_comments then
    failwith (name ^ " comment metadata");
  (match (electric, metadata Mode.indent_on_input mode) with
  | None, None -> ()
  | Some examples, Some predicate ->
      List.iter
        (fun (input, expected) ->
          if predicate (Mode.text input) <> expected then
            failwith (name ^ " indentOnInput: " ^ input))
        examples
  | _ -> failwith (name ^ " indentOnInput missing or spurious"));
  if Option.is_some (metadata Mode.electric_input mode) then
    failwith (name ^ " unexpected separate electricInput")
