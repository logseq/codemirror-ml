(** Search queries and commands using CodeMirror's production State types.
    The application links the native or Melange implementation of
    [codemirror-ml.regexp] for its target. *)

type query = Codemirror_ml_state.Editor_state.t Search_core.query
type match_ = String of Search_core.string_match | Regexp of Search_core.regexp_match

val query :
  ?replace:Codemirror_ml_state.Utf16.t ->
  ?case_sensitive:bool ->
  ?literal:bool ->
  ?regexp:bool ->
  ?whole_word:bool ->
  ?test:(Search_text.t -> Codemirror_ml_state.Editor_state.t -> Search_text.span -> bool) ->
  Codemirror_ml_state.Utf16.t ->
  query

val valid : query -> bool

val get_cursor :
  ?from:int ->
  ?to_:int ->
  Codemirror_ml_state.Editor_state.t ->
  query ->
  (unit -> match_ option, Codemirror_regexp.compile_error) result
(** Iterate nonoverlapping matches in a half-open UTF-16 document range.
    Regexp syntax errors are returned. The query predicate sees the original
    match and the supplied State, including its active language data. *)

val get_document_cursor :
  ?from:int ->
  ?to_:int ->
  Codemirror_ml_state.Text.t ->
  query ->
  (unit -> match_ option, Codemirror_regexp.compile_error) result
(** As [get_cursor], with a default editor state for the supplied document. *)

type config

val configure :
  ?case_sensitive:bool ->
  ?literal:bool ->
  ?regexp:bool ->
  ?whole_word:bool ->
  unit ->
  config

val search : ?config:config -> unit -> Codemirror_ml_state.Extension.t
(** Install search state, with optional defaults for the initial query. *)

val set_search_query : query Codemirror_ml_state.State_effect.key
(** Update the current query when search state is installed. *)

val get_search_query : Codemirror_ml_state.Editor_state.t -> query
(** Return the installed query, or derive a default from the main selection. *)

val search_panel_open : Codemirror_ml_state.Editor_state.t -> bool

val find_next : Codemirror_ml_state.Editor_state.command
val find_previous : Codemirror_ml_state.Editor_state.command
val select_matches : Codemirror_ml_state.Editor_state.command
val replace_next : Codemirror_ml_state.Editor_state.command
val replace_all : Codemirror_ml_state.Editor_state.command
(** These commands decline when search state is absent or the query is
    invalid. A view can open or focus its panel in that case. Navigation
    requests scrolling through the transaction. *)

val select_selection_matches : Codemirror_ml_state.Editor_state.command
val select_next_occurrence : Codemirror_ml_state.Editor_state.command
(** These commands derive the query from the current selection and do not
    require the search extension. *)

(** Shared State implementation for the EditorView adapter. *)
val default_query : ?fallback:query -> Codemirror_ml_state.Editor_state.t -> query
val toggle_panel : bool Codemirror_ml_state.State_effect.key

type field_value = private { query : query; valid : bool; panel_open : bool }

val installed : Codemirror_ml_state.Editor_state.t -> field_value option
val highlight_margin : int

val iter_highlight_matches :
  Codemirror_ml_state.Editor_state.t ->
  query -> from:int -> to_:int -> (Search_text.span -> unit) -> unit
(** Visit query matches with the upstream highlight margin around the range. *)

val literal_match_spans :
  Search_text.t -> Search_text.t -> Search_text.span -> Search_text.span Seq.t

val navigate :
  ?effects:(Search_text.span -> Codemirror_ml_state.Selection_range.t ->
    Codemirror_ml_state.State_effect.t list) ->
  Search_core.direction ->
  Codemirror_ml_state.Editor_state.command

val replace_next_with_effects :
  ?effects:(Search_text.span option ->
    (Search_text.span * Codemirror_ml_state.Selection_range.t) option ->
    Codemirror_ml_state.State_effect.t list) ->
  unit ->
  Codemirror_ml_state.Editor_state.command

val replace_all_with_effects :
  ?effects:(int -> Codemirror_ml_state.State_effect.t list) ->
  unit ->
  Codemirror_ml_state.Editor_state.command

val select_next_occurrence_with_scroll :
  ?scroll:(int -> Codemirror_ml_state.State_effect.t) ->
  state:Codemirror_ml_state.Editor_state.t ->
  dispatch:(Codemirror_ml_state.Transaction.t -> unit) ->
  unit -> bool
