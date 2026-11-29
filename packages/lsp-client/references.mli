(** Find and navigate to the references returned by the language server. *)

type entry = {
  uri : string;
  file_name : string;
  line_number : int;
  before : string;
  matched : string;
  after : string;
}

type panel = {
  label : string;
  close_label : string;
  class_name : string;
  entries : entry list;
}

type key =
  | Escape
  | Arrow_up
  | Arrow_down
  | Page_up
  | Page_down
  | Home
  | End
  | Enter
  | Space

type actions = {
  key : key -> bool;
  activate : int -> unit;
  close : unit -> unit;
}
(** Forward listbox keys, option clicks by zero-based index, and the close
    button. Escape from the listbox also returns focus to the source editor. *)

type panel_handle = {
  set_selection : int -> unit;
  focus : unit -> unit;
  close : unit -> unit;
}
(** [set_selection] changes the selected option, [focus] focuses the listbox,
    and [close] removes the host surface. *)

type host = Plugin.editor -> panel -> actions -> panel_handle

val extension : host -> Codemirror_ml_state.Extension.t
(** Install the panel host on this editor. Removing the extension or the LSP
    editor plugin, replacing the panel, or destroying the editor closes the
    panel and releases its mapping. Files outside the request mapping use the
    file provided by the workspace for their preview and the displayed document
    for navigation. *)

val find_references : Plugin.editor -> bool
val close_reference_panel : Plugin.editor -> bool

val find_references_keymap : (string * (Plugin.editor -> bool)) list
(** Shift-F12 always prevents the default action. Escape consumes the key when
    there is an open references panel. *)
