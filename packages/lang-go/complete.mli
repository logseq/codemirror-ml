open Codemirror_ml_state
open Codemirror_ml_autocomplete

val local_completion_source : Completion.producer
val resolved_node : Editor_state.t -> int -> Lezer_common.Syntax_node.t
val suppressed : Lezer_common.Syntax_node.t -> bool
