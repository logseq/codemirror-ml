(** Bounded EditContext transport mapped to the live EditorView State. All
    document positions are UTF-16 code-unit offsets. *)

type t
type enable = Android | Always | Disabled

val create :
  ?enable:enable ->
  content:Dom.element ->
  get_state:(unit -> Codemirror_ml_state.Editor_state.t) ->
  editable:bool ->
  apply_edit:
    (Codemirror_ml_view.Domchange.edit ->
    Codemirror_ml_state.Selection_range.t option ->
    unit) ->
  apply_selection:(Codemirror_ml_state.Editor_selection.t -> unit) ->
  composition_start:(unit -> unit) ->
  composition_end:(unit -> unit) ->
  ?set_formatting:(Codemirror_ml_view.Decoration.set -> unit) ->
  char_rect:(int -> Geometry.rect option) ->
  selection_rect:(unit -> Geometry.rect option) ->
  unit ->
  t option
(** [Android] is the upstream default. [Always] opts into available
    implementations on supported desktop platforms. The callbacks must
    synchronously publish any accepted input and call [sync] with its update.
    Rejected input is rolled back in the browser's context. *)

val active : t -> bool
(** True when an editable element currently uses this bridge. Route native
    EditContext composition events through the bridge while it is active. *)

val sync : t -> editable:bool -> 'view Codemirror_ml_view.View_update.t -> unit
(** Apply a published update. Synchronize text and selection here. Call
    [measure] separately in the host's read phase after rendering. *)

val measure : t -> unit
(** Publish viewport-space control and selection bounds to the browser. *)

val handle_beforeinput :
  t ->
  pos_from_dom:(Dom.point -> int option) ->
  [ `Text_input ] Input.event ->
  bool
(** Handle EditContext spell-check replacements with a browser target range. The
    caller prevents the default action when this returns [true]. *)

val end_composition : t -> unit
(** End the bridge's composition, including resynchronizing drifted text. *)

val reset : t -> editable:bool -> unit
(** Reinitialize after wholesale replacement of the State returned by
    [get_state]. *)

val detach : t -> unit
(** Remove listeners and the browser context. Repeated removal is safe. *)
