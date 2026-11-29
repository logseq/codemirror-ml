val define_css_completion_source :
  (Lezer_common.Tree.Syntax_node.t -> bool) ->
  Codemirror_ml_autocomplete.Editor.source

val css_completion_source : Codemirror_ml_autocomplete.Editor.source

val property_names :
  (unit -> string list option) -> Codemirror_ml_state.Extension.t
