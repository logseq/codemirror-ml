(** Shared typed callbacks and language metadata for CodeMirror legacy modes. *)

module Stream = Codemirror_ml_streamparser.String_stream
module Text = Stream.Text
module Parser = Codemirror_ml_streamparser.Stream_parser
type metadata = Codemirror_ml_state.Editor_state.Language_data.value list
type 'state t = ('state, metadata) Parser.t

type block_comment = { open_ : string; close : string }
type comment_tokens = { line : string option; block : block_comment option }
type electric_input = Disabled | Pattern of (Text.t -> bool)

val comment_tokens : comment_tokens Codemirror_ml_state.Typed_key.t
val indent_on_input : (Text.t -> bool) Codemirror_ml_state.Typed_key.t
val electric_input : electric_input Codemirror_ml_state.Typed_key.t
val close_brackets : string list Codemirror_ml_state.Typed_key.t
val autocomplete : string list Codemirror_ml_state.Typed_key.t

val data :
  ?line:string ->
  ?block:string * string ->
  ?indent_on_input:(Text.t -> bool) ->
  ?electric_input:electric_input ->
  ?close_brackets:string list ->
  ?autocomplete:string list ->
  ?word_chars:string ->
  metadata ->
  metadata

val text : string -> Text.t
(** Decode a UTF-8 constant. Rejects malformed UTF-8. *)

val regexp : ?flags:string -> string -> Codemirror_regexp.t
(** Compile a constant ECMAScript pattern. Rejects invalid patterns. *)

val test : Codemirror_regexp.t -> Text.t -> bool
(** Test for a match anywhere in the input, starting with [lastIndex = 0]. *)

val match_regexp :
  ?consume:bool -> Codemirror_regexp.t -> Stream.t -> Text.t option array option
(** Match an indexed expression against the start of the remaining stream.
    Capture zero is the entire match. Omitted groups are [None]. *)
