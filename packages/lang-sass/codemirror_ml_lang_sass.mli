(** Sass language support based on [@codemirror/lang-sass] 6.0.2. *)

val sass_language :
  Lezer_sass.indent_context Codemirror_ml_language.Language.Lr_language.t
(** The SCSS language with Sass indentation, folding and comment metadata. *)

val sass_completion_source : Codemirror_ml_autocomplete.Editor.source
(** CSS properties and value keywords, plus CSS and Sass variables. *)

val sass : ?indented:bool -> unit -> Codemirror_ml_language.Language.Support.t
(** Sass language and completion support. The default is SCSS. Use
    [~indented:true] for classical indentation-based Sass. *)
