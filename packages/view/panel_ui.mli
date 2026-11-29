(** A host-independent editor panel. Hosts retain the controls of panels with
    a stable [id], updating their values and forwarding input synchronously. *)

module State = Codemirror_ml_state

type text = { name : string; value : State.Utf16.t; label : string; main : bool }
type checkbox = { name : string; label : string; checked : bool }

type control =
  | Text of text
  | Commit_text of text
      (** Key release and change events commit all live field values. *)
  | Checkbox of checkbox
  | Commit_checkbox of checkbox
      (** A change event commits all live field values. *)
  | Button of { name : string; label : string; title : string option }
  | Icon_button of { name : string; glyph : string; label : string }
  | Label of { field : string; label : string }
  | Submit_button of { name : string; label : string }
  | Break

type fields = {
  text : string -> State.Utf16.t option;
  checked : string -> bool option;
}

type event =
  | Text_changed of string * State.Utf16.t
  | Checked of string * bool
  | Click of string
  | Submit
  | Form_submit of (string -> State.Utf16.t option)
      (** Read a submitted text field when the result is processed. *)
  | Commit of fields
      (** Read the live values of all text and checkbox controls together. *)
  | Key of string option * Keymap.event
      (** The optional name identifies a text field receiving the key. *)

type t = {
  id : string;
  class_name : string;
  top : bool;
  position : int;
  scope : string option;
  controls : control list;
  on_event : event -> bool;
}

type focus = { field : string; select : bool }
