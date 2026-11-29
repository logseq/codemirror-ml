open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Parser = Mode.Parser
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let metadata (type a) (key : a Key.t) (parser : _ Mode.t) : a option =
  let find (Data.Value (candidate, value)) : a option =
    match Key.equal key candidate with Some Refl -> Some value | None -> None
  in
  Option.bind parser.language_data (List.find_map find)

let tokenize (parser : _ Mode.t) state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:3 (Mode.text line) in
  let rec loop attempts acc =
    if Stream.eol stream then List.rev acc
    else if attempts = 10 then failwith ("Tokenizer made no progress on " ^ line)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      if stop > start then loop 0 ((stop, style) :: acc)
      else loop (attempts + 1) ((stop, style) :: acc)
  in
  if line = "" then parser.blank_line state 3;
  loop 0 []

let token_trace tokens =
  tokens
  |> List.map (fun (pos, style) ->
      Printf.sprintf "%d:%s" pos (Option.value ~default:"-" style))
  |> String.concat " "

let check_cases name (parser : _ Mode.t) lines =
  if parser.name <> name then failwith ("Incorrect parser name for " ^ name);
  let state = parser.start_state 3 in
  List.iter
    (fun (line, tokens, indents) ->
      let copy = parser.copy_state state in
      List.iter
        (fun state ->
          let actual = tokenize parser state line in
          if actual <> tokens then
            failwith
              (Printf.sprintf "%s %S\nexpected %s\nactual   %s" name line
                 (token_trace tokens) (token_trace actual));
          List.iter2
            (fun after expected ->
              if
                parser.indent state (Mode.text after) ~unit_width:3
                <> Some expected
              then
                failwith
                  (Printf.sprintf "%s indent after %S before %S" name line after))
            Oracle_cases.indent_inputs indents)
        [ state; copy ])
    lines

let check_comments line parser =
  let block = Some { Mode.open_ = "/*"; close = "*/" } in
  if metadata Mode.comment_tokens parser <> Some { Mode.line; block } then
    failwith "Incorrect comment metadata"

let () =
  List.iter
    (fun (name, lines) -> check_cases name Sass.sass lines)
    Oracle_cases.cases;
  check_comments (Some "//") Sass.sass;
  if metadata Mode.autocomplete Sass.sass <> Some Css.keywords.all then
    failwith "Incorrect Sass autocomplete metadata"
