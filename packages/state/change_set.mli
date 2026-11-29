(** Immutable changes tied to a specific original document length. *)

type t
type insert = String of Utf16.t | Text of Text.t

type spec =
  | Edit of { from : int; to_ : int option; insert : insert option }
  | Set of t
  | Specs of spec list

val of_spec : ?line_separator:Utf16.t -> length:int -> spec -> t
(** Build changes in original document coordinates. Nested sets must have the
    same original length. String insertions split on CRLF, CR or LF by default,
    or on the specified nonempty separator. Invalid ranges or nested set lengths
    raise [Invalid_argument]. *)

val empty : int -> t
val desc : t -> Change_desc.t
val length : t -> int
val new_length : t -> int
val is_empty : t -> bool

val apply : t -> Text.t -> Text.t
(** Apply to a document of the original length. A mismatch raises
    [Invalid_argument]. *)

val invert : t -> Text.t -> t
(** Construct changes that undo this set using the original document. *)

val map : t -> ?before:bool -> Change_desc.t -> t
(** Map the changes over another change starting in the same document. [before]
    controls how ties are ordered and defaults to [false]. *)

val map_desc : t -> ?before:bool -> Change_desc.t -> Change_desc.t
(** Map and expose the changes through the description interface. The mapped
    description still serializes as a change set, including inserted text. *)

val compose : t -> t -> t
(** Compose consecutive edits, where the second starts in the document produced
    by the first. *)

val inverted_desc : t -> Change_desc.t
val compose_desc : t -> Change_desc.t -> Change_desc.t
val map_pos : t -> ?assoc:int -> int -> int

val map_pos_tracked :
  t -> assoc:int -> mode:Change_desc.map_mode -> int -> int option

val touches_range : t -> from:int -> ?to_:int -> unit -> Change_desc.touch
val iter_gaps : t -> (int -> int -> int -> unit) -> unit

val iter_changed_ranges :
  t -> ?individual:bool -> (int -> int -> int -> int -> unit) -> unit

val iter_changes :
  t -> ?individual:bool -> (int -> int -> int -> int -> Text.t -> unit) -> unit
(** Calls the callback with old start and end, new start and end, and the
    inserted text. Adjacent changes are reported together unless [individual] is
    true. *)

val filter : t -> (int * int) list -> t * Change_desc.t
(** Given sorted, nonoverlapping blocked intervals in original coordinates,
    return the retained set and a description of the removed changes. *)

val to_string : t -> string
val to_json : t -> Json.t

val of_json : Json.t -> t
(** Decode unchanged lengths and arrays of an old length and inserted lines.
    Numeric values must be representable as OCaml integers. Invalid JSON raises
    [Invalid_argument]. *)
