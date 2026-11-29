(** Retained tooltip views and two-phase positioning. *)

module Surface = Tooltip.Surface

type 'view entry = Tip of 'view Tooltip.t | Hover of 'view Tooltip.t list

type ('view, 'measure) hooks = {
  request : ('view, 'measure) Measure.request -> unit;
  in_view : unit -> bool;
  coords : int -> View_host.rect option;
  direction : unit -> View_host.direction;
  line_height : unit -> float;
  leave : bool -> unit;
  report : string -> exn -> unit;
}

type 'view measured
type 'view t

val create :
  surface:Surface.t ->
  view:'view ->
  hooks:('view, 'view measured option) hooks ->
  'view Tooltip.config ->
  'view t

val reconcile :
  'view t ->
  ?update:'view View_update.t ->
  'view Tooltip.config ->
  'view entry list ->
  unit

val refresh : 'view t -> unit
val update : 'view t -> 'view View_update.t -> unit
val get : 'view t -> 'view Tooltip.t -> 'view Tooltip.contents option
val hover_node : 'view t -> Surface.node option
val destroy : 'view t -> unit
