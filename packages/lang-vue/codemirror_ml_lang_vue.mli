(** Vue template support for [@codemirror/lang-vue] 0.1.3. *)

module Template = Template

val vue_language :
  Lezer_html.context Codemirror_ml_language.Language.Lr_language.t
(** Vue templates built on the default HTML language with the [selfClosing]
    dialect, interpolation and directive parsing. *)

val vue :
  ?base:Codemirror_ml_lang_html.configured_html ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install Vue template support. An optional [base] from
    [Codemirror_ml_lang_html.configure_html] supplies the HTML parser
    configuration and its support extensions. The default HTML parser
    configuration shares [vue_language]. *)
