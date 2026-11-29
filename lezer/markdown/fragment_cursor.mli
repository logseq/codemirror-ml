type t
(** The cursor into a reusable portion of a prior Markdown parse. *)

val create : Lezer_common.Fragment.t list -> Lezer_common.Input.t -> t

val take :
  t ->
  pos:int ->
  line_start:int ->
  limit:int ->
  context_hash:int ->
  max_anonymous_size:int ->
  ((int * Lezer_common.Tree.t) list * int) option
(** If a safe prefix can be reused, return its subtrees and the absolute
    position at the end of the last block. Positions are input-relative. *)
