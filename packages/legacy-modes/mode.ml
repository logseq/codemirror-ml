module Stream = Codemirror_ml_streamparser.String_stream
module Text = Stream.Text
module Parser = Codemirror_ml_streamparser.Stream_parser
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key
module Regexp = Codemirror_regexp

type metadata = Codemirror_ml_state.Editor_state.Language_data.value list
type 'state t = ('state, metadata) Parser.t

type block_comment = { open_ : string; close : string }
type comment_tokens = { line : string option; block : block_comment option }
type electric_input = Disabled | Pattern of (Text.t -> bool)

let comment_tokens = Key.create ()
let indent_on_input = Codemirror_ml_language.Indent.on_input
let electric_input = Key.create ()
let close_brackets = Key.create ()
let autocomplete = Key.create ()

let text value =
  match Text.of_utf8 value with
  | Ok value -> value
  | Error _ -> invalid_arg "Legacy_modes.Mode.text"

let data ?line ?block ?indent_on_input:indent ?electric_input:electric
    ?close_brackets:brackets ?autocomplete:completion ?word_chars rest =
  let add key value rest =
    match value with None -> rest | Some value -> Data.Value (key, value) :: rest
  in
  let block = Option.map (fun (open_, close) -> { open_; close }) block in
  let comments =
    if Option.is_some line || Option.is_some block then Some { line; block }
    else None
  in
  rest
  |> add Data.word_chars (Option.map text word_chars)
  |> add autocomplete completion |> add close_brackets brackets
  |> add electric_input electric |> add indent_on_input indent
  |> add comment_tokens comments

let regexp_input value =
  Text.to_code_units value |> Regexp.Utf16.of_code_units

let regexp ?flags source =
  match Regexp.compile ?flags (regexp_input (text source)) with
  | Ok re -> re
  | Error _ -> invalid_arg ("Legacy_modes.Mode.regexp: " ^ source)

let test re value = Option.is_some (fst (Regexp.exec re (regexp_input value)))

let regexp_cache = Stream.cache_key ()

let match_regexp ?consume re stream =
  let matcher suffix =
    let line = Stream.memoize_line regexp_cache regexp_input stream in
    let start = Regexp.Utf16.length line - Text.length suffix in
    match fst (Regexp.exec_suffix re line ~start) with
    | None -> None
    | Some matched ->
        let slice ({ start; stop } : Regexp.span) =
          Text.sub suffix start (stop - start)
        in
        let span = Regexp.span matched in
        if span.start <> 0 then None
        else
          let first = slice span in
          let result =
            Array.init (Regexp.capture_count matched + 1) (fun i ->
                Option.map slice (Regexp.capture matched i))
          in
          Some { Stream.index = Some 0; first; result }
  in
  Stream.match_regexp ?consume stream matcher
