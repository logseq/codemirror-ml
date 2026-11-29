(** Editor-independent pieces of CodeMirror's stream-language driver. *)

module String_stream = Codemirror_ml_streamparser.String_stream

type token_error = Failed_to_advance

val read_token :
  ('state, 'language_data) Codemirror_ml_streamparser.Stream_parser.t ->
  String_stream.t ->
  'state ->
  (string option, token_error) result
(** Set the token start and allow up to ten calls for the tokenizer to advance
    past it. A successful token may have no style. *)
