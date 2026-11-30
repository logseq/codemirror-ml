(** Handlebars syntax highlighting based on [@xiechao/codemirror-lang-handlebars]. *)

val tag_language : bool Codemirror_ml_language.Language.Lr_language.t
(** The template language without HTML highlighting. *)

val handlebars :
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Highlight Handlebars templates and parse template text with the given base
    language, which defaults to HTML. Include the base's support extensions. *)
