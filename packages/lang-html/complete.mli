val element_name :
  ?max:int ->
  Codemirror_ml_state.Text.t ->
  Lezer_common.Syntax_node.t option ->
  Codemirror_ml_state.Utf16.t

val source : Schema.t -> Codemirror_ml_autocomplete.Editor.source
val is_space : int -> bool
