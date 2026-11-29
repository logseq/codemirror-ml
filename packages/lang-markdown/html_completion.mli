val source :
  (unit -> ('view, 'node) Codemirror_ml_autocomplete.Completion.t list) ->
  ( Codemirror_ml_state.Editor_state.t,
    'view,
    'node,
    Codemirror_ml_state.Change_desc.t )
  Codemirror_ml_autocomplete.Completion.source
(** Complete an HTML tag prefix immediately before the cursor, using an options
    provider shared with the HTML package. *)
