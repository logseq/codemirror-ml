(** Sass language support based on [@codemirror/lang-sass] 6.0.2. *)

val sass_language :
  Lezer_sass.indent_context Codemirror_ml_language.Language.Lr_language.t
(** The SCSS language with Sass indentation, folding and comment metadata. *)

val sass : ?indented:bool -> unit -> Codemirror_ml_language.Language.Support.t
(** Use [~indented:true] for classical indented Sass. The default is SCSS. *)
