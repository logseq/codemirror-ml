(** Editor support for JSON, corresponding to [@codemirror/lang-json] v6.0.2. *)

val json_language : unit Codemirror_ml_language.Language.Lr_language.t
val json : unit -> Codemirror_ml_language.Language.Support.t

val json_parse_linter :
  unit ->
  Codemirror_ml_state.Editor_state.t ->
  ('view, 'node) Codemirror_ml_lint.Lint.diagnostic list
(** Return a single error with an empty range when the document is invalid JSON.
    Messages follow the pinned Node v24.21.0 [JSON.parse] syntax errors. Their
    bytes use UTF-8, with WTF-8 encoding when an error quotes an unpaired UTF-16
    surrogate.

    Like upstream, a line reference embedded in an error excerpt can raise
    [Invalid_argument] when it names a line outside the document. *)
