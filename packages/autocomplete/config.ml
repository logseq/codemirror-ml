(* Adapted from CodeMirror autocomplete 6.20.4 (MIT).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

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

module Fields = Editor.Config

type options = {
  fields : Fields.t;
  tooltip_class : (Editor.Editor_state.t -> string) option;
  option_class : (Completion.editor_completion -> string) option;
  add_to_options : option_content list;
}

let bool = Fields.field ~equal:Bool.equal
let time = Fields.field ~equal:Float.equal
let activate_on_typing = bool "activateOnTyping"
let activate_on_completion = Fields.field ~equal:( == ) "activateOnCompletion"
let activate_on_typing_delay = time "activateOnTypingDelay"
let select_on_open = bool "selectOnOpen"
let override = Fields.field ~equal:( == ) "override"
let close_on_blur = bool ~combine:( && ) "closeOnBlur"
let max_rendered_options = Fields.field ~equal:Int.equal "maxRenderedOptions"
let default_keymap = bool ~combine:( && ) "defaultKeymap"
let above_cursor = bool "aboveCursor"
let icons = bool ~combine:( && ) "icons"
let position_info = Fields.field ~equal:( == ) "positionInfo"
let filter_strict = bool ~combine:( || ) "filterStrict"
let compare_completions = Fields.field ~equal:( == ) "compareCompletions"
let interaction_delay = time "interactionDelay"
let update_sync_time = time "updateSyncTime"

let set field value config =
  match value with
  | None -> config
  | Some value -> Fields.set config field value

let make ?activate_on_typing:typing ?activate_on_completion:activate
    ?activate_on_typing_delay:delay ?select_on_open:select ?override:sources
    ?close_on_blur:blur ?max_rendered_options:max_options ?default_keymap:keymap
    ?above_cursor:above ?tooltip_class ?option_class ?icons:show_icons
    ?(add_to_options = []) ?position_info:position ?filter_strict:strict
    ?compare_completions:compare ?interaction_delay:interaction
    ?update_sync_time:sync () =
  let fields =
    Fields.empty
    |> set activate_on_typing typing
    |> set activate_on_completion activate
    |> set activate_on_typing_delay delay
    |> set select_on_open select |> set override sources
    |> set close_on_blur blur
    |> set max_rendered_options max_options
    |> set default_keymap keymap |> set above_cursor above
    |> set icons show_icons |> set position_info position
    |> set filter_strict strict
    |> set compare_completions compare
    |> set interaction_delay interaction
    |> set update_sync_time sync
  in
  { fields; tooltip_class; option_class; add_to_options }

let compare_utf16 a b =
  let len_a = Editor.Utf16.length a and len_b = Editor.Utf16.length b in
  let len = min len_a len_b in
  let rec compare index =
    if index = len then Int.compare len_a len_b
    else
      let order =
        Int.compare (Editor.Utf16.get a index) (Editor.Utf16.get b index)
      in
      if order = 0 then compare (index + 1) else order
  in
  compare 0

let default_compare a b =
  let lower = Codemirror_unicode.Case.to_lowercase in
  let a = Editor.Utf16.of_code_units (Completion.sort_label a) in
  let b = Editor.Utf16.of_code_units (Completion.sort_label b) in
  let folded = compare_utf16 (lower a) (lower b) in
  if folded = 0 then compare_utf16 b a else folded

let join_classes providers value =
  List.filter_map
    (fun provider ->
      let name = provider value in
      if name = "" then None else Some name)
    providers
  |> String.concat " "

let combine (options : options list) =
  let fields =
    match
      Fields.combine_config (List.map (fun option -> option.fields) options)
    with
    | Ok fields -> fields
    | Error (Fields.Conflict name) ->
        invalid_arg ("Conflicting autocomplete configuration for " ^ name)
  in
  let get field default = Option.value (Fields.get fields field) ~default in
  let tooltip_classes =
    List.filter_map (fun (o : options) -> o.tooltip_class) options
  in
  let option_classes =
    List.filter_map (fun (o : options) -> o.option_class) options
  in
  {
    activate_on_typing = get activate_on_typing true;
    activate_on_completion = get activate_on_completion (fun _ -> false);
    activate_on_typing_delay = get activate_on_typing_delay 100.;
    select_on_open = get select_on_open true;
    override = Fields.get fields override;
    close_on_blur = get close_on_blur true;
    max_rendered_options = get max_rendered_options 100;
    default_keymap = get default_keymap true;
    above_cursor = get above_cursor false;
    tooltip_class = join_classes tooltip_classes;
    option_class = join_classes option_classes;
    icons = get icons true;
    add_to_options =
      List.concat_map (fun (o : options) -> o.add_to_options) options;
    position_info = Fields.get fields position_info;
    filter_strict = get filter_strict false;
    compare_completions = get compare_completions default_compare;
    interaction_delay = get interaction_delay 75.;
    update_sync_time = get update_sync_time 100.;
  }

let facet = Editor.Facet.define ~combine ()
let get state = Editor.Editor_state.facet state facet

let comparator (config : t) compare_text =
  match compare_text with
  | Some compare when config.compare_completions == default_compare ->
      (fun a b -> compare (Completion.sort_label a) (Completion.sort_label b))
  | _ -> config.compare_completions
