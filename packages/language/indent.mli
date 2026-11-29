(** Indentation unit rules shared by future EditorState facet integration and
    callers that already have ordered configuration values. *)

module Text = Codemirror_ml_streamparser.String_stream.Text

type indent_unit
type unit_error = Invalid_indent_unit of Text.t

val resolve_unit : Text.t list -> (indent_unit, unit_error) result
(** Use the highest-precedence value, or default to two spaces. An explicit
    unit must be nonempty homogeneous ECMAScript whitespace. *)

val get_indent_unit : tab_size:int -> indent_unit -> int
(** Return the width of the unit in columns. *)

val indent_string : tab_size:int -> indent_unit -> columns:int -> Text.t
(** Render indentation. A tab unit uses as many full-width tabs as possible,
    followed by spaces for the remaining columns. [tab_size] must be positive. *)
