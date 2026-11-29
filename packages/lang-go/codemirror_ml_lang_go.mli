(** Go editor support from the pinned [@codemirror/lang-go] 6.0.1. *)

val go_language : bool Codemirror_ml_language.Language.Lr_language.t
(** The Go grammar with editor language data, indentation, and folding. *)

val go : unit -> Codemirror_ml_language.Language.Support.t
(** Installs the language, keyword and snippet completions, and local completions. *)

type completion_view = {
  apply_snippet :
    Codemirror_ml_autocomplete.Snippet.template ->
    (completion_view, unit) Codemirror_ml_autocomplete.Completion.t ->
    from:int -> to_:int -> unit;
}
(** The host's snippet application operation, called with the picked item and
    UTF-16 replacement range. Completion queries can omit the view. *)

type completion_source =
  ( Codemirror_ml_state.Editor_state.t,
    completion_view,
    unit,
    Codemirror_ml_state.Change_desc.t )
  Codemirror_ml_autocomplete.Completion.source

val snippets :
  (completion_view, unit) Codemirror_ml_autocomplete.Completion.t list

val local_completion_source : completion_source
(** Completes names from the innermost enclosing Go scope outward. *)

val completion_sources :
  completion_source Codemirror_ml_language.Language.Data.key
(** Read via [Editor_state.language_data_at]. The Go support contributes the
    snippet/keyword source followed by the local source. *)
