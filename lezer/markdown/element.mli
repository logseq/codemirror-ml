type t
(** Syntax elements produced by [@lezer/markdown] extension callbacks. All
    positions are document-relative UTF-16 offsets. *)

val make : ?children:t list -> int -> int -> int -> t
val of_tree : Lezer_common.Tree.t -> int -> t
val is_tree : t -> bool
val type_id : t -> int
val from : t -> int
val to_ : t -> int
val children : t -> t list
val to_tree : Lezer_common.Node_set.t -> t -> Lezer_common.Tree.t

val inject_marks : t list -> t list -> t list
(** Merge composite markup with already parsed inline elements. *)
