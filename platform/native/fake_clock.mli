type t

val create : unit -> t
val capability : t -> Clock.t
val advance_to : t -> float -> unit
val run_frame : t -> unit
