(** Reusable portions of a tree for incremental parsing. All positions and
    offsets are in UTF-16 code units. *)

type changed_range = { from_a : int; to_a : int; from_b : int; to_b : int }
(** A replacement, with endpoints in the old document ([a]) and the new document
    ([b]). *)

type t = private {
  from : int;
  to_ : int;
  tree : Tree.t;
  offset : int;
  open_start : bool;
  open_end : bool;
}
(** [from] and [to_] are in the updated document. Add [offset] to a document
    position to obtain its position in [tree]. An open boundary means the
    fragment abuts a change, or (for [open_end]) an unfinished parse. *)

val create :
  ?open_start:bool ->
  ?open_end:bool ->
  from:int ->
  to_:int ->
  offset:int ->
  Tree.t ->
  t

val add_tree : ?fragments:t list -> ?partial:bool -> Tree.t -> t list
(** Prepends a fresh fragment from zero to the tree length and retains the
    existing fragments extending past that length. [partial] opens the end of
    the fresh fragment. *)

val apply_changes : ?min_gap:int -> t list -> changed_range list -> t list
(** Removes or splits fragments around sorted edits and adjusts their positions.
    [min_gap], defaulting to 128, is the minimum length of an unchanged gap to
    retain. With no edits, returns the original list. *)
