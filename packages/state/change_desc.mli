(** An immutable description of edits without their inserted text. Positions and
    lengths count UTF-16 code units. *)

type t
type map_mode = Simple | Track_del | Track_before | Track_after
type touch = Untouched | Touched | Covered

val length : t -> int
val new_length : t -> int
val is_empty : t -> bool

val map_pos : t -> ?assoc:int -> int -> int
(** Map a position through the changes. Negative [assoc] associates with the
    preceding character. The default is [-1]. Positions beyond the original
    document length raise [Invalid_argument]. *)

val map_pos_tracked : t -> assoc:int -> mode:map_mode -> int -> int option
(** [Track_del] returns [None] inside a deleted span. [Track_before] and
    [Track_after] also track the right and left boundaries, respectively. *)

val touches_range : t -> from:int -> ?to_:int -> unit -> touch
(** Touching includes either endpoint. [Covered] requires a single change that
    strictly contains both endpoints. *)

val iter_gaps : t -> (int -> int -> int -> unit) -> unit
(** Calls the callback with the old start, new start and length of each gap. *)

val iter_changed_ranges :
  t -> ?individual:bool -> (int -> int -> int -> int -> unit) -> unit
(** Calls the callback with the old start and end, then the new start and end.
    Adjacent changes are reported together unless [individual] is true. *)

val inverted : t -> t

val compose : t -> t -> t
(** Compose consecutive edits. The first description's new length must match the
    second description's old length. *)

val map : t -> ?before:bool -> t -> t
(** Map one set of edits over another starting in the same document. [before]
    controls how ties are ordered and defaults to [false]. *)

val to_string : t -> string

val to_json : t -> Json.t
(** Encode section lengths as a flat array. A description returned by the
    set-specific mapping operation retains the set's JSON representation. *)

val of_json : Json.t -> t
(** Decode a flat array of section lengths. Numeric values must be representable
    as OCaml integers. Invalid JSON raises [Invalid_argument]. *)

(** Internal bridge for [Change_set]. The list preserves section boundaries, and
    [-1] in a pair's second position denotes an unchanged section. *)
module Internal : sig
  val of_sections : (int * int) list -> t
  val of_set_sections : (int * int) list -> (int -> Text.t option) -> t
  val sections : t -> (int * int) list
end
