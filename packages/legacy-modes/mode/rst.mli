(** Native reStructuredText tokenizer based on CodeMirror 5.65.18. *)

type state

val rst : state Mode.t
(** Highlight RST markup and embedded Python and sTeX with UTF-16 offsets. Pass
    this tokenizer to [Codemirror_ml_language.Stream_parser.define_legacy] to
    construct an editor language. *)
