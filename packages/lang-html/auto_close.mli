val handler :
  Codemirror_ml_language.Language.t ->
  Codemirror_ml_view.Editor_view.t ->
  Codemirror_ml_view.Domchange.edit ->
  default:(unit -> Codemirror_ml_state.Transaction.t) ->
  bool
