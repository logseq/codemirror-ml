open Codemirror_ml_state
open Codemirror_ml_autocomplete

type completion_view = {
  apply_snippet :
    Snippet.template ->
    (completion_view, unit) Completion.t ->
    from:int -> to_:int -> unit;
}

type completion_source =
  (Editor_state.t, completion_view, unit, Change_desc.t) Completion.source

val completion_sources : completion_source Codemirror_ml_language.Language.Data.key
val local_completion_source : completion_source
val resolved_node : Editor_state.t -> int -> Lezer_common.Syntax_node.t
val suppressed : Lezer_common.Syntax_node.t -> bool
