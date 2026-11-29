(** Language server completion from CodeMirror LSP Client 6.3.1. *)

module Autocomplete = Codemirror_ml_autocomplete.Completion
module Editor_state = Codemirror_ml_state.Editor_state

type editor = Codemirror_ml_view.Editor_view.t
type documentation = { classes : string list; html : string }
type item = (editor, documentation) Autocomplete.t

type source =
  ( Editor_state.t,
    editor,
    documentation,
    Codemirror_ml_state.Change_set.t )
  Autocomplete.source

type popup = {
  from : int;
  options : (item * Codemirror_ml_autocomplete.Filter.span list) list;
  selected : int;
  documentation : documentation option;
  disabled : bool;
}

type host = {
  show : editor -> popup option -> unit;
  unicode : Codemirror_ml_autocomplete.Filter.unicode;
  compare_completions : item -> item -> int;
  page_step : editor -> int option;
}
(** [show] renders or closes the popup. Route interaction back through the
    commands below. Presentation runs in the view lifecycle and must not
    dispatch synchronously. Supply the host's JavaScript-compatible casing and
    locale collation for platform-specific ranking, and [page_step] for the
    number of rows to move by when paging the popup. *)

val default_host : host
(** A headless host with deterministic portable ranking. *)

val server_completion_source : source

val source_extension : source -> Codemirror_ml_state.Extension.t
(** Add a regular autocomplete source to the editor's language data. *)

val server_completion :
  ?override:bool ->
  ?valid_for:
    (Autocomplete.text -> from:int -> to_:int -> Editor_state.t -> bool) ->
  ?activate_on_typing:bool ->
  ?activate_on_typing_delay:int ->
  ?interaction_delay:int ->
  ?host:host ->
  unit ->
  Codemirror_ml_state.Extension.t
(** Installs completion queries and popup presentation. [override] restricts
    queries to the language server. Delays are milliseconds. *)

val current_completions : editor -> item list
val start_completion : editor -> bool

val move_completion_selection :
  ?by:[ `Option | `Page ] -> forward:bool -> editor -> bool

val accept_completion : editor -> bool

val accept_completion_at : editor -> int -> bool
(** Accept the given popup row, for hosts that handle pointer selection. *)

val close_completion : editor -> bool

val commit_completion : editor -> character:Autocomplete.text -> bool
(** Applies the selected item if [character] commits it. The host should still
    let the original input event insert the character. *)

val picked_completion : item Codemirror_ml_state.Annotation.key
