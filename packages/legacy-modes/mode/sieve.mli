(** CodeMirror's Sieve stream mode. *)

type state

val sieve : state Mode.t
(** Sieve tokenizer and indentation callbacks, including the indent-on-input
    language-data predicate. *)
