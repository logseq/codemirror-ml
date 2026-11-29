(** Retained DOM controls for shared editor panels. *)

type t

val create :
  root:Dom.root ->
  editor:Dom.element ->
  scroller:Dom.element ->
  keys:Key_event.t ->
  view:(unit -> Codemirror_ml_view.Editor_view.t option) ->
  t

val sync : t -> Codemirror_ml_view.Panel_ui.t list -> unit
val has_focus : t -> field:string option -> string -> bool
val focus : t -> string -> Codemirror_ml_view.Panel_ui.focus -> unit
val announce : t -> Codemirror_ml_state.Utf16.t list -> unit
val destroy : t -> unit
