(** The CodeMirror Legacy Modes 6.5.5 VHDL tokenizer. *)

type state

val vhdl : state Mode.t
(** The state copy shares delimiter alignment with its source, as in upstream.
    Each copy can push or pop its own context independently. *)
