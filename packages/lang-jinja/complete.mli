module Completion = Codemirror_ml_autocomplete.Completion
module State = Codemirror_ml_state

type ('view, 'node) config = {
  tags : ('view, 'node) Completion.t list;
  variables : ('view, 'node) Completion.t list;
  properties :
    (State.Utf16.t list ->
    State.Editor_state.t ->
    (State.Editor_state.t, 'view) Completion.context ->
    ('view, 'node) Completion.t list)
    option;
}

val default_config : ('view, 'node) config

val source :
  ?config:('view, 'node) config ->
  unit ->
  (State.Editor_state.t, 'view, 'node, State.Change_desc.t) Completion.source
