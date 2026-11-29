(** Cypher query language mode from CodeMirror Legacy Modes 6.5.5. *)

type state
(** Tokenizer state with shallow context copies, as in upstream StreamLanguage.
*)

val cypher : state Mode.t
