(** CodeMirror Jinja template parsing and editor language properties. *)

val tag_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Jinja template language before embedding a base language. *)

val make_jinja :
  Codemirror_ml_language.Language.t ->
  unit Codemirror_ml_language.Language.Lr_language.t
(** Overlay the given base language's parser over template text and raw text. *)

val jinja_language : unit Codemirror_ml_language.Language.Lr_language.t
(** Jinja with the default HTML parser embedded in template text. *)

module Completion = Codemirror_ml_autocomplete.Completion
module State = Codemirror_ml_state
module Autocomplete = Codemirror_ml_autocomplete.Editor

type ('view, 'node) completion_config = {
  tags : ('view, 'node) Completion.t list;
  variables : ('view, 'node) Completion.t list;
  properties :
    (State.Utf16.t list ->
    State.Editor_state.t ->
    (State.Editor_state.t, 'view) Completion.context ->
    ('view, 'node) Completion.t list)
    option;
}

val default_completion_config : ('view, 'node) completion_config

val jinja_completion_source :
  ?config:('view, 'node) completion_config ->
  unit ->
  (State.Editor_state.t, 'view, 'node, State.Change_desc.t) Completion.source

type completion_config_provider = {
  config : 'view 'node. ('view, 'node) Autocomplete.host -> ('view, 'node) completion_config;
}
(** Supply completion options for the active editor host. A provider that
    only creates label-based options can ignore its host argument. *)

val jinja :
  ?config:completion_config_provider ->
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install Jinja over HTML by default. A supplied base keeps its support
    extensions. In base regions, bracket completion pairs opening braces.
    Inserting a percent sign between braces through editor input pairs the
    percent signs. Jinja completions are available through
    [Autocomplete.sources_at]. *)

val jinja_with_base :
  ?config:completion_config_provider ->
  base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install Jinja over an explicit base language. *)

val close_percent_brace :
  State.Editor_state.t ->
  from:int ->
  to_:int ->
  State.Utf16.t ->
  State.Transaction.t option
(** Build the transaction for typing [%] between matching braces. Returns
    [None] for input outside that context. Input hosts can dispatch the
    returned transaction when they handle a normalized text input. *)
