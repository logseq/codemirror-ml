(** Legacy sTeX stream parsers. Both modes reset to text at a blank line. *)

type state

val stex : state Mode.t
(** Start in text, with support for entering delimited math. *)

val stex_math : state Mode.t
(** Start in math without a closing delimiter. *)
