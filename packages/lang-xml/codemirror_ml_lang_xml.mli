(** Editor language support for [@codemirror/lang-xml] 6.1.0. *)

include module type of Complete

val xml_language :
  Lezer_xml.context Codemirror_ml_language.Language.Lr_language.t

val auto_close_tags : Codemirror_ml_state.Extension.t
(** Attach closing-tag insertion to the editor's normalized input facet. *)

val xml :
  ?elements:element_spec list ->
  ?attributes:attr_spec list ->
  ?auto_close_tags:bool ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install the XML language, schema completions, and automatic closing tags.
    Set [auto_close_tags] to [false] to disable closing tags. *)
