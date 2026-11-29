(** CodeMirror search panel, view commands and highlights. Search query and
    State integration are shared with {!Search_state}. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type config

val configure :
  ?top:bool ->
  ?case_sensitive:bool ->
  ?literal:bool ->
  ?whole_word:bool ->
  ?regexp:bool ->
  ?create_panel:(View.Editor_view.t -> unit -> View.Panel_ui.t) ->
  ?scroll_to_match:
    (State.Selection_range.t -> View.Editor_view.t -> State.State_effect.t) ->
  unit ->
  config
(** A custom panel's constructor runs once on opening and returns a renderer.
    The renderer can read the current query and use [set_search_query] in event
    callbacks. Search supplies the stable panel ID and uses the custom panel's
    main text control, when present, to focus it on reopening. *)

val search : ?config:config -> unit -> State.Extension.t
(** Enable the search State field, panel and match highlighter. Opening the
    panel installs this extension when missing. *)

val query :
  ?replace:State.Utf16.t ->
  ?case_sensitive:bool ->
  ?literal:bool ->
  ?regexp:bool ->
  ?whole_word:bool ->
  ?test:(Search_text.t -> State.Editor_state.t -> Search_text.span -> bool) ->
  State.Utf16.t ->
  Search_state.query

val set_search_query : Search_state.query State.State_effect.key
val get_search_query : State.Editor_state.t -> Search_state.query
val search_panel_open : State.Editor_state.t -> bool
val open_search_panel : View.Editor_view.command
val close_search_panel : View.Editor_view.command
val find_next : View.Editor_view.command
val find_previous : View.Editor_view.command
val select_matches : View.Editor_view.command
val replace_next : View.Editor_view.command
val replace_all : View.Editor_view.command
val select_selection_matches : State.Editor_state.command
val select_next_occurrence : State.Editor_state.command
val search_keymap : View.Editor_view.key_binding list

val highlight_selection_matches :
  ?highlight_word_around_cursor:bool ->
  ?min_selection_length:int ->
  ?max_matches:int ->
  ?whole_words:bool ->
  unit ->
  State.Extension.t
(** Mark visible occurrences of the single current selection, or of the word at
    a cursor when requested. The selected span itself is skipped. *)
