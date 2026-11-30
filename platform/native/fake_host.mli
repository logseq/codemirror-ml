(** Deterministic reference host for native view tests. No wall clock or
    platform UI service is consulted. *)

type 'custom t
type 'custom node
type transfer

val create : ?clipboard:Input.clipboard -> unit -> 'custom t
(** Pass a shared clipboard to model multiple views in the same environment. *)

val host : 'custom t -> ('custom, 'custom node) Host.t

val advance_to : 'custom t -> float -> unit
(** Deliver due timers in deadline and registration order. Time is absolute in
    milliseconds from creation. This does not deliver frame callbacks. *)

val run_frame : 'custom t -> unit
(** Deliver the pending frame callbacks in registration order using the
    current time. Requests made during delivery wait for the next call.
    Both kinds of time step finish running ready callbacks before re-raising
    the first exception. *)

val emit :
  'custom t ->
  ?time_ms:float ->
  ?route:Input.route ->
  ?target:'custom node ->
  ?related_target:'custom node ->
  ?default_prevented:bool ->
  Input.event ->
  Input.disposition
(** Deliver a host event at the supplied time or current clock time. Updates
    focus and selection observations before notifying the listener. Pointer capture retargets
    move/up/cancel events and is implicitly lost on up or cancel. *)

val set_geometry :
  'custom t -> 'custom node Geometry.t -> unit
(** Replace the layout provider. Emit an invalidation separately to model the
    native toolkit's delivery order. Reads see the latest provider. *)

val empty_geometry : unit -> 'custom node Geometry.t
(** A detached layout with no measurements or scroll targets. *)

val scroll_target :
  ?element:'node ->
  ?initial:Geometry.point ->
  ?stop_at_boundary:bool ->
  bounds:Geometry.rect ->
  scale:Geometry.point ->
  x:(float * float) option ->
  y:(float * float) option ->
  unit ->
  'node Geometry.scroll_target
(** Enabled axes clamp to their (min, max) local offsets. A disabled axis
    stays at zero. Tests can emit [Input.Scrolled] after applying a delta. *)

val children :
  'custom t -> 'custom node -> 'custom node list

val content :
  'custom t -> 'custom node -> 'custom Surface.content

val node_id : 'custom t -> 'custom node -> int
(** Stable within this host, including across retained moves. *)

val attributes : 'custom t -> 'custom node -> Surface.attributes
val placement : 'custom t -> 'custom node -> Geometry.rect option

val set_rect :
  'custom t -> 'custom node -> Geometry.rect option -> unit
(** Attach a measured client rectangle, independently of the requested
    placement. *)

val editable : 'custom t -> bool
val surrounding_text : 'custom t -> Input.surrounding_text option

val last_focus_request :
  'custom t -> ('custom node * bool) option
(** The target and its [prevent_scroll] flag. *)

val make_transfer :
  ?files:Input.file list -> (Input.format * Input.text) list -> transfer

val make_clipboard : (Input.format * Input.text) list -> Input.clipboard

val transfer : transfer -> Input.transfer
val drag_actions : transfer -> Input.drag_action list

val file :
  'custom t ->
  ?mime_type:string ->
  delay_ms:float ->
  name:string ->
  (Input.text, Input.transfer_error) result ->
  Input.file
(** A scripted asynchronous file read. Cancellation prevents delivery. *)
