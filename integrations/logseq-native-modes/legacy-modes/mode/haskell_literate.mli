(** Bird-style literate Haskell ([.lhs]) as highlighted by CodeMirror 5.65.18. *)

type state

val haskell_literate : state Mode.t
(** A [>] at the start of a line is a [meta] token and the remaining text is
    tokenized as Haskell. Prose lines are comments and preserve Haskell lexer
    state. *)
