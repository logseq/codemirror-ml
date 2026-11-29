(** Chrome Android selection-handle coordination for a browser editor. *)

type t

val create :
  content:Dom.element -> flush_selection:(unit -> unit) -> unit -> t option

val touch_cancel : t -> unit
(** Start deferring DOM selection writes when Chrome takes over the gesture. *)

val selection_changed : t -> unit
(** Extend an active drag's quiet period. The host still reads the selection. *)

val defer_selection_write : t -> bool
(** True during a handle drag. Remember the suppressed write for one flush. *)

val before_selection_write : t -> dom_focus:Dom.node option -> unit
(** Restore focus to a focused editor when Chrome put its selection in an
    uneditable child. Call immediately before a required DOM selection write. *)

val end_selection : t -> unit
(** Finish the gesture immediately, as on [contextmenu]. *)

val destroy : t -> unit

val supports_edit_context : Dom.element -> android_only:bool -> bool
(** Upstream uses EditContext on Android with Chromium 126 or later.
    [android_only:false] also allows supported desktop browsers. *)

val mac_or_android : Dom.element -> bool
