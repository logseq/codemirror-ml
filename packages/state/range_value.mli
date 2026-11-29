(** Value metadata for persistent range sets. *)

type 'a kind
(** A family of values with a shared payload comparison. *)

type 'a t

val create_kind : equal:('a -> 'a -> bool) -> 'a kind
(** Create a fresh comparison family. *)

val create :
  ?kind:'a kind ->
  ?start_side:int ->
  ?end_side:int ->
  ?map_mode:Change_desc.map_mode ->
  ?point:bool ->
  'a ->
  'a t
(** Sides default to [0], the map mode to [Track_del], and [point] to [false]. A
    nonempty point shadows covered ranges during span traversal. *)

val payload : 'a t -> 'a
val start_side : 'a t -> int
val end_side : 'a t -> int
val map_mode : 'a t -> Change_desc.map_mode
val point : 'a t -> bool

val equal : 'a t -> 'a t -> bool
(** Equality first checks value identity. Distinct values are compared only when
    created with the same kind. *)
