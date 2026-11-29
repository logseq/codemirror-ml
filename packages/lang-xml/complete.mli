open Codemirror_ml_autocomplete
open Codemirror_ml_state

type completion = {
  fields :
    'view 'node.
    ('view, 'node) Editor.host -> ('view, 'node) Completion.t ->
    ('view, 'node) Completion.t;
}
(** Adjust a default completion using the active backend's capabilities.
    The schema supplies the final label. *)

type attribute_value =
  | Value of Utf16.t
  | Value_completion of Utf16.t * completion

type attr_spec = {
  name : Utf16.t;
  values : attribute_value list option;
  global : bool;
  completion : completion option;
}

type attribute = Attribute_name of Utf16.t | Attribute_spec of attr_spec

type element_spec = {
  name : Utf16.t;
  children : Utf16.t list option;
  text_content : Utf16.t list;
  top : bool;
  attributes : attribute list;
  completion : completion option;
}

val attr :
  ?values:attribute_value list -> ?global:bool -> ?completion:completion ->
  Utf16.t -> attr_spec

val element :
  ?children:Utf16.t list -> ?text_content:Utf16.t list -> ?top:bool ->
  ?attributes:attribute list -> ?completion:completion -> Utf16.t -> element_spec

val complete_from_schema : element_spec list -> attr_spec list -> Editor.source
(** Produce a completion source for the pinned XML schema rules. Positions
    and all labels use UTF-16. *)
