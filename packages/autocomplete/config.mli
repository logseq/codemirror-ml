module Editor = Codemirror_ml_state
module View = Codemirror_ml_view

type option_content = {
  position : int;
  render :
    Completion.editor_completion ->
    Editor.Editor_state.t ->
    View.Editor_view.t ->
    View.Overlay.node option;
}

type info_position = { style : string option; class_name : string option }

type position_info =
  View.Editor_view.t ->
  list:View.View_host.rect ->
  option:View.View_host.rect ->
  info:View.View_host.rect ->
  space:View.View_host.rect ->
  info_position

type compare_completions =
  Completion.editor_completion -> Completion.editor_completion -> int

type t = {
  activate_on_typing : bool;
  activate_on_completion : Completion.editor_completion -> bool;
  activate_on_typing_delay : float;
  select_on_open : bool;
  override : Completion.editor_source list option;
  close_on_blur : bool;
  max_rendered_options : int;
  default_keymap : bool;
  above_cursor : bool;
  tooltip_class : Editor.Editor_state.t -> string;
  option_class : Completion.editor_completion -> string;
  icons : bool;
  add_to_options : option_content list;
  position_info : position_info option;
  filter_strict : bool;
  compare_completions : compare_completions;
  interaction_delay : float;
  update_sync_time : float;
}

type options

val make :
  ?activate_on_typing:bool ->
  ?activate_on_completion:(Completion.editor_completion -> bool) ->
  ?activate_on_typing_delay:float ->
  ?select_on_open:bool ->
  ?override:Completion.editor_source list ->
  ?close_on_blur:bool ->
  ?max_rendered_options:int ->
  ?default_keymap:bool ->
  ?above_cursor:bool ->
  ?tooltip_class:(Editor.Editor_state.t -> string) ->
  ?option_class:(Completion.editor_completion -> string) ->
  ?icons:bool ->
  ?add_to_options:option_content list ->
  ?position_info:position_info ->
  ?filter_strict:bool ->
  ?compare_completions:compare_completions ->
  ?interaction_delay:float ->
  ?update_sync_time:float ->
  unit ->
  options
(** Delays are milliseconds. An empty override disables language sources. Supply
    a comparator when the host requires locale-specific collation. *)

val facet : (options, t) Editor.Facet.t
val get : Editor.Editor_state.t -> t
val comparator : t -> (int array -> int array -> int) option -> compare_completions
