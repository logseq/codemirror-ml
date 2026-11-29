module Completion = Codemirror_ml_autocomplete.Completion
module State = Codemirror_ml_state

type ('view, 'node) config = {
  tags : ('view, 'node) Completion.t list;
  filters : ('view, 'node) Completion.t list;
  variables : ('view, 'node) Completion.t list;
  properties :
    (State.Utf16.t list ->
    State.Editor_state.t ->
    (State.Editor_state.t, 'view) Completion.context ->
    ('view, 'node) Completion.t list)
    option;
}

type ('view, 'node) source =
  (State.Editor_state.t, 'view, 'node, State.Change_desc.t) Completion.source

val default_config : ('view, 'node) config

val source : ?config:('view, 'node) config -> unit -> ('view, 'node) source
(** Complete filters, tags, expressions, and property paths in the current
    editor tree. Additional configured options precede the built-in options. *)

val close_percent_brace :
  State.Editor_state.t ->
  from:int ->
  to_:int ->
  State.Utf16.t ->
  State.Transaction.t option
(** For a typed percent between adjacent braces, replace selections with two
    percent signs and set each cursor between them. Hosts can dispatch the
    returned transaction from their normalized-input handler. *)
