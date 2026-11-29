(** Angular template language support for [@codemirror/lang-angular] 0.1.4. *)

val content_parser : unit Lezer_lr.Parse.t
(** Parses Angular template text with the [Content] top rule. *)

val attribute_parser : unit Lezer_lr.Parse.t
(** Parses an Angular attribute with the [Attribute] top rule. *)

val angular_language :
  Lezer_html.context Codemirror_ml_language.Language.Lr_language.t
(** Angular templates over the default HTML language with self-closing tags. *)

val angular :
  ?base:Codemirror_ml_lang_html.configured_html ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Adds Angular parsing, bracket, and indentation metadata to the given HTML
    configuration. Use [Codemirror_ml_lang_html.configure_html] to customize the
    base HTML parser and support extensions. *)
