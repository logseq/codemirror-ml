(** Browser clipboard and drag transport for a live editor. *)

type t

val create :
  root:Dom.root ->
  editor:Dom.element ->
  content:Dom.element ->
  view:Codemirror_ml_view.Editor_view.t ->
  flush:(unit -> unit) ->
  ?draggable_widget:(Dom.node -> Codemirror_ml_view.Clipboard.span option) ->
  ?position:(Codemirror_ml_view.View_host.point -> int option) ->
  unit ->
  t
(** [flush] commits pending browser edits before a writable paste. The default
    [position] uses the view's imprecise hit test when a drop can insert text.
    [draggable_widget] resolves the widget containing an explicitly draggable
    event target, when the renderer can supply its document span. *)

val drag_moves_selection :
  ( [ `Drag ] Input.event -> bool,
    ([ `Drag ] Input.event -> bool) list )
  Codemirror_ml_state.Facet.t
(** The first configured predicate determines whether a drop of this editor's
    own drag deletes its source. By default Alt copies on macOS and iOS, and
    Control copies elsewhere. *)

val copy : t -> [ `Clipboard ] Input.event -> bool
val cut : t -> [ `Clipboard ] Input.event -> bool
val paste_payload : [ `Clipboard ] Input.event -> Codemirror_ml_view.Clipboard.paste_payload

val paste_data : t -> Codemirror_ml_view.Clipboard.paste_payload -> bool
(** Apply a declined paste event using the state after pending edits were flushed. *)

val paste : t -> [ `Clipboard ] Input.event -> bool
val dragstart : t -> [ `Drag ] Input.event -> bool
val dragend : t -> [ `Drag ] Input.event -> bool
val dragover : t -> [ `Drag ] Input.event -> bool
val dragleave : t -> [ `Drag ] Input.event -> bool

val drop : t -> [ `Drag ] Input.event -> bool
(** Invoke after the view's extension handlers. A [true] result requests
    cancellation of the browser default. The capture fallback, drag lifecycle
    and native dragover/leaving all allow the browser default. *)

val update : t -> Codemirror_ml_state.Change_desc.t -> unit
(** Map an active drag source through committed changes. *)

val is_dragging : t -> bool
(** Whether the browser has started a drag from this editor. *)

val cancel_drag : t -> unit
(** Clear a drag when pointer arbitration cancels its gesture. *)

val destroy : t -> unit
(** Cancel pending clipboard captures and discard pending file drop results. *)
