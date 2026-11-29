(** Client-space geometry and scroll positioning. *)

type rect = { left : float; right : float; top : float; bottom : float }
type direction = Ltr | Rtl
type side = Before | After
type delta = { dx : float; dy : float }

type 'owner covered = {
  owner : 'owner;
  left : float option;
  right : float option;
  top : float option;
  bottom : float option;
}
(** Absolute client-space edges of visible content. *)

type 'owner ancestor

val element :
  bounds:rect ->
  offset_width:float ->
  offset_height:float ->
  client_width:float ->
  client_height:float ->
  scroll_x:bool ->
  scroll_y:bool ->
  stop:bool ->
  contains:('owner -> bool) ->
  scroll_by:(delta -> delta) ->
  'owner ancestor
(** The host resolves overflow and scrollability on each axis. A fixed or sticky
    element sets [stop]. The callback takes and returns deltas in untransformed
    scroll units. The returned delta reflects actual movement after the host
    clamps and rounds it. *)

val viewport : bounds:rect -> scroll_by:(delta -> unit) -> 'owner ancestor

val scroll_rect_into_view :
  'owner ancestor list ->
  covered:'owner covered list ->
  side:side ->
  direction:direction ->
  x:Scroll_target.strategy ->
  y:Scroll_target.strategy ->
  x_margin:float ->
  y_margin:float ->
  rect ->
  unit
(** Traverse scroll ancestors, starting at the editor's own scroller. *)

val range_rect :
  coords_at:(int -> side -> rect option) ->
  Codemirror_ml_state.Selection_range.t ->
  (rect * side) option
(** Resolve the head first with its attachment, then union the anchor's
    rectangle when it is available. The returned side favors the head for a
    range too large to fit. *)

val reveal :
  Scroll_target.t ->
  ?handlers:(Scroll_target.t -> bool) list ->
  ?on_handler_error:(exn -> unit) ->
  coords_at:(int -> side -> rect option) ->
  line_top:(int -> float) ->
  set_scroll:(left:float -> top:float -> unit) ->
  direction:direction ->
  offset_width:float ->
  offset_height:float ->
  covered:'owner covered list ->
  'owner ancestor list ->
  unit
(** Snapshots restore the editor's own scroll offsets directly. For ordinary
    requests the first handler to return [true] consumes the request. *)
