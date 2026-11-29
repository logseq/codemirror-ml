(** Stream parsers for MscGen, Msgenny, and Xu. *)

type state

val mscgen : state Mode.t
val msgenny : state Mode.t
val xu : state Mode.t
