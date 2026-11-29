(** A nonempty group of editor ranges, with a designated primary range. *)

type t

val single : ?head:int -> int -> t

val create : ?main_index:int -> Selection_range.t list -> t
(** Sorts by position and merges overlaps. Touching ranges may coexist when the
    later range is nonempty. The main index refers to the given list before sorting.
    Raises [Invalid_argument] for an empty list or an invalid main index. *)

val ranges : t -> Selection_range.t list
val main : t -> Selection_range.t
val main_index : t -> int
val map : t -> ?assoc:int -> Change_desc.t -> t
val equal : t -> t -> ?include_assoc:bool -> unit -> bool
val as_single : t -> t
val add_range : t -> ?main:bool -> Selection_range.t -> t
val replace_range : t -> ?which:int -> Selection_range.t -> t
val to_json : t -> Json.t

val of_json : Json.t -> t
(** Preserves the order of ranges in JSON, like CodeMirror. *)

val check : t -> doc_length:int -> unit
(** Raises [Invalid_argument] when a range's upper boundary exceeds the document length. *)
