(** Oz legacy tokenizer. *)

type state

val oz : state Mode.t

val indent_on_inut : (Mode.Text.t -> bool) Codemirror_ml_state.Typed_key.t
(** The electric predicate under upstream's misspelled [indentOnInut] key. *)
