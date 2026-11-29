type t
(** An opaque parser identity that trees can retain for reuse checks. *)

val create : unit -> t
(** Allocate a fresh identity. *)

val equal : t -> t -> bool
