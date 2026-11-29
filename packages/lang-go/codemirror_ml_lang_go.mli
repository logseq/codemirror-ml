(** Go editor support from the pinned [@codemirror/lang-go] 6.0.1. *)

val go_language : bool Codemirror_ml_language.Language.Lr_language.t
(** The Go grammar with editor language data, indentation, and folding. *)

val go : unit -> Codemirror_ml_language.Language.Support.t
(** Installs the language, keyword and snippet completions, and local completions. *)

val snippets : Codemirror_ml_autocomplete.Completion.editor_completion list

val local_completion_source :
  Codemirror_ml_autocomplete.Completion.producer
(** Completes names from the innermost enclosing Go scope outward. *)
