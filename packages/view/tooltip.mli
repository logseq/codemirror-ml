(** Tooltip descriptions and the shared placement calculation. *)

module Surface = View_host.Tooltip_surface

type 'view contents = {
  content : Surface.content;
  offset : View_host.point option;
  coords : (int -> View_host.rect option) option;
  overlap : bool option;
  resize : bool option;
  mount : ('view -> unit) option;
  update : ('view View_update.t -> unit) option;
  destroy : (unit -> unit) option;
  positioned : (View_host.rect -> unit) option;
}

val contents :
  ?offset:View_host.point ->
  ?coords:(int -> View_host.rect option) ->
  ?overlap:bool ->
  ?resize:bool ->
  ?mount:('view -> unit) ->
  ?update:('view View_update.t -> unit) ->
  ?destroy:(unit -> unit) ->
  ?positioned:(View_host.rect -> unit) ->
  Surface.content ->
  'view contents

type 'view t = {
  pos : int;
  end_ : int option;
  above : bool;
  strict_side : bool;
  arrow : bool;
  clip : bool;
  create : 'view -> 'view contents;
}

val make :
  ?end_:int ->
  ?above:bool ->
  ?strict_side:bool ->
  ?arrow:bool ->
  ?clip:bool ->
  pos:int ->
  ('view -> 'view contents) ->
  'view t
(** Keep the [create] function stable across state updates to retain its mounted
    contents. Offsets use UTF-16 code units. *)

type 'view config = {
  position : Surface.position option;
  parent : Surface.payload option;
  space : ('view -> View_host.rect) option;
}

val config :
  ?position:Surface.position ->
  ?parent:Surface.payload ->
  ?space:('view -> View_host.rect) ->
  unit ->
  'view config

val combine_config : 'view config list -> 'view config

type side = Before | After

type 'view hover_result =
  | Immediate of 'view t list
  | Async of ((('view t list, exn) result -> unit) -> unit -> unit)
      (** Start the lookup, returning an idempotent cancellation callback. Both
          completion and cancellation run on the editor host domain. *)

type hide_on_change =
  | Never
  | Any_change
  | Touch
      (** The pinned upstream version closes on any document or explicit
          selection change for both [Any_change] and [Touch]. *)

type placement_options = {
  above : bool;
  strict_side : bool;
  arrow : bool;
  clip : bool;
  overlap : bool;
  resize : bool;
  offset : View_host.point;
}

val place :
  geometry:Surface.geometry ->
  position:Surface.position ->
  direction:View_host.direction ->
  line_height:float ->
  occupied:View_host.rect list ->
  anchor:View_host.rect option ->
  width:float ->
  height:float ->
  placement_options ->
  bool * (Surface.placement * View_host.rect option) option
(** Resolve the sticky side, local placement, and client-space collision box. *)
