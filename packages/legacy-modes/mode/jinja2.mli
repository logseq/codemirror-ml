(** Legacy Jinja2 stream tokenizer. *)

type state

val block_comment_line : string Codemirror_ml_state.Typed_key.t
(** Upstream places the line marker inside [commentTokens.block]. *)

val jinja2 : state Mode.t
