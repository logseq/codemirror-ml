(** The CodeMirror Legacy Modes 6.5.5 Stylus stream parser. *)

type state

val stylus : state Mode.t
(** Uses the upstream default shallow copy. Copies have independent tokenizer
    and context pointers, and share mutations to inherited contexts. *)
