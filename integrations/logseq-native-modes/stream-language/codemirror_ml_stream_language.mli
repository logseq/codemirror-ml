(** CodeMirror's editor-independent stream-language driver. *)

module String_stream = Codemirror_ml_streamparser.String_stream
module Language = Codemirror_ml_language.Language
module Indent = Codemirror_ml_language.Indent

type token_error = Failed_to_advance

val read_token :
  ('state, 'language_data) Codemirror_ml_streamparser.Stream_parser.t ->
  String_stream.t ->
  'state ->
  (string option, token_error) result
(** Set the token start and allow up to ten calls for the tokenizer to advance
    past it. A successful token may have no style. *)

val define :
  ?token_table:
    (string * Codemirror_ml_lezer_highlight.Highlight.Tag.t list) list ->
  ?indent:
    ('state ->
    String_stream.Text.t ->
    Indent.Tree_indent_context.t ->
    int option) ->
  ('state, Language.Data.t) Codemirror_ml_streamparser.Stream_parser.t ->
  Language.t
(** Create a non-nesting language from a line-oriented tokenizer. The optional
    [token_table] extends the standard highlight tags. The optional [indent]
    callback receives the complete indentation context and takes precedence over
    the tokenizer's unit-width callback. *)

val define_legacy :
  ('state, Codemirror_ml_state.Editor_state.Language_data.value list)
    Codemirror_ml_streamparser.Stream_parser.t ->
  Language.t
(** Install a legacy mode as a CodeMirror language, with its typed metadata
    available through the editor's language data queries. *)
