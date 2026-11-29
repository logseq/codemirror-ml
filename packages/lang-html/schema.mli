type text = Codemirror_ml_state.Utf16.t
type attribute_spec = Free_form | Values of text list

type tag_spec = {
  attrs : (text * attribute_spec) list;
  global_attrs : bool;
  children : text list option;
}

val tag_spec :
  ?attrs:(text * attribute_spec) list ->
  ?global_attrs:bool ->
  ?children:text list ->
  unit ->
  tag_spec

module Names : Set.S with type elt = text

type t

val default : t

val create :
  ?extra_tags:(text * tag_spec) list ->
  ?extra_global_attributes:(text * attribute_spec) list ->
  unit ->
  t

val allowed_children : t -> text -> text list
val attribute_names : t -> text -> text list
val attribute_values : t -> tag:text -> text -> text list option
