(** Editor language support for [@codemirror/lang-xml] 6.1.0. *)

include module type of Complete

val xml_language :
  Lezer_xml.context Codemirror_ml_language.Language.Lr_language.t

type input_handler =
  Codemirror_ml_view.Editor_view.t ->
  Codemirror_ml_view.Domchange.edit ->
  default:(unit -> Codemirror_ml_state.Transaction.t) -> bool

type input_handler_facet =
  (input_handler, input_handler list) Codemirror_ml_state.Facet.t

val auto_close_tags : input_handler_facet -> Codemirror_ml_state.Extension.t
(** Attach automatic closing-tag insertion to the editor's normalized input
    facet. Pass [Editor_view.input_handler] when the host provides it. *)

val xml :
  ?elements:element_spec list ->
  ?attributes:attr_spec list ->
  ?input_handler:input_handler_facet ->
  ?auto_close_tags:bool ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install the XML language and its schema completion source. Supplying the
    host's [input_handler] facet enables automatic closing tags unless
    [auto_close_tags] is false. *)
