(** Indentation unit rules, with a facet for integration with EditorState. *)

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

exception Invalid_unit of Text.t

val unit_facet : (Text.t, indent_unit) Codemirror_ml_state.Facet.t
(** The highest-precedence contribution wins. An invalid winning unit raises
    [Invalid_unit] when the state configuration is resolved. *)

val state_indent_unit : Codemirror_ml_state.Editor_state.t -> int
val state_indent_string : Codemirror_ml_state.Editor_state.t -> columns:int -> Text.t

val on_input : (Text.t -> bool) Codemirror_ml_state.Typed_key.t
(** The language data key for the [indentOnInput] predicate. *)
