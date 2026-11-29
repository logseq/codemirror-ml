(** The ASCII edit algebra used by the standalone fixtures. *)

type t
type state_effect = string * int

val of_specs : int -> (int * int * string) list -> t
val empty : t -> bool
val apply : t -> string -> string
val compose : t -> t -> t
val map : before:bool -> t -> t -> t

module Ops :
  Collab.Operations
    with type change_set = t
     and type state_effect = state_effect
     and type error = string
