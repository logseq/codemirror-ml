(** Retained typed surfaces for tooltips, panels, and gutter content. *)

type anchor = { pos : int; above : bool; strict_side : bool; arrow : bool }
type slot = Tooltip of anchor | Panel of [ `Top | `Bottom ] | Gutter of [ `Before | `After ]

type handlers = {
  click : (unit -> bool) option;
  mouse_down : (unit -> bool) option;
  keydown : (Keymap.event -> bool) option;
  mouse_enter : (unit -> unit) option;
  mouse_leave : (unit -> unit) option;
  mouse_move : (unit -> unit) option;
  scroll : (unit -> unit) option;
}

type tag = Text of Codemirror_ml_state.Utf16.t | Element of string
type box = { left : float; top : float; right : float; bottom : float }
type measured = { box : box; parent : box; space : box; by_id : string -> box option }
type position = { class_name : string option; style : string option }
type node

val text : string -> node
val text16 : Codemirror_ml_state.Utf16.t -> node
val element :
  ?key:string -> ?attrs:View_attributes.t ->
  ?on_click:(unit -> bool) -> ?on_mouse_down:(unit -> bool) ->
  ?on_keydown:(Keymap.event -> bool) -> ?on_mouse_enter:(unit -> unit) ->
  ?on_mouse_leave:(unit -> unit) -> ?on_mouse_move:(unit -> unit) ->
  ?on_scroll:(unit -> unit) ->
  ?focus:bool -> ?reveal:bool -> ?anchor:int ->
  ?position:(measured -> position) ->
  string -> node list -> node

type t = private {
  key : string;
  slot : slot;
  content : node;
  anchor_id : string option;
}
val make : key:string -> ?anchor_id:string -> slot -> node -> t
(** An anchored tooltip can prefer the rectangle of another overlay's node. *)

val place_tooltip :
  anchor -> viewport:box -> target:box -> width:float -> height:float ->
  (box * bool) option

module Retained : sig
  type 'node ops = {
    create : tag -> 'node;
    text : 'node -> Codemirror_ml_state.Utf16.t -> unit;
    attributes : 'node -> previous:View_attributes.t -> View_attributes.t -> unit;
    handlers : 'node -> handlers -> (unit -> unit);
    insert : parent:'node -> before:'node option -> 'node -> unit;
    detach : 'node -> unit;
    release : 'node -> unit;
    focus : 'node -> unit;
    reveal : 'node -> unit;
  }
  type 'node t
  val create : 'node ops -> 'node -> 'node t
  val update : 'node t -> node list -> bool
  val clear : 'node t -> unit
  val root : 'node t -> 'node
  val iter_anchors : 'node t -> ('node -> int -> unit) -> unit
  val position : 'node t -> space:box -> bounds:('node -> box option) -> unit
end

module Mounts : sig
  type overlay = t
  type 'node t
  val create :
    'node Retained.ops ->
    mount:(slot -> 'node) ->
    layout:(slot -> 'node Retained.t -> anchor_node:'node option -> unit) ->
    'node t

  val create_keyed :
    'node Retained.ops ->
    mount:(slot -> 'node) ->
    layout:(key:string -> slot -> 'node Retained.t -> anchor_node:'node option -> unit) ->
    'node t
  val update : 'node t -> overlay list -> bool
  val roots : 'node t -> 'node list
  val by_id : 'node t -> string -> 'node option
  val clear : 'node t -> unit
end
