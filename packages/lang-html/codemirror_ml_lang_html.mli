(** HTML completion for [@codemirror/lang-html] 6.4.12. *)

type text = Codemirror_ml_state.Utf16.t

(** Attribute names can complete without an enumerated set of values. *)
type attribute_spec = Free_form | Values of text list

type tag_spec = {
  attrs : (text * attribute_spec) list;
  global_attrs : bool;
  children : text list option;
}
(** A tag's local attributes, whether it offers global attributes, and the
    optional set of allowed child tags. *)

val tag_spec :
  ?attrs:(text * attribute_spec) list ->
  ?global_attrs:bool ->
  ?children:text list ->
  unit ->
  tag_spec
(** Defaults to global attributes and unrestricted children. *)

val html_completion_source : Codemirror_ml_autocomplete.Editor.source
(** Complete HTML tag names, closing tags, attribute names and values against
    the active editor state's syntax tree. *)

val html_completion_source_with :
  ?extra_tags:(text * tag_spec) list ->
  ?extra_global_attributes:(text * attribute_spec) list ->
  unit ->
  Codemirror_ml_autocomplete.Editor.source
(** Create a completion source with additional tags or global attributes.
    Supplied entries replace existing entries with the same name. *)

val auto_close_tags_handler :
  Codemirror_ml_language.Language.t ->
  Codemirror_ml_view.Editor_view.t ->
  Codemirror_ml_view.Domchange.edit ->
  default:(unit -> Codemirror_ml_state.Transaction.t) ->
  bool
(** Complete the typed HTML tag for the active language. When handled, dispatch
    the default insertion followed by the completion transaction. This function
    has the editor input-handler signature after binding a language. *)
