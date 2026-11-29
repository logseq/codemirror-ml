(** Scan reusable trees in monotonically increasing document positions. *)

type t

val create : Lezer_common.Fragment.t list -> min_repeat:int -> t
val node_at : t -> int -> Lezer_common.Tree.t option
val last_repeat : t -> (int * Lezer_common.Tree.t) option
