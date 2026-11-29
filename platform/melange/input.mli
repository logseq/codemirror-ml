(** Event delivery and native payloads used by [input.ts] and [domobserver.ts].
    Callbacks run synchronously on the browser event dispatch stack. *)

type 'kind event
type 'kind name
type subscription

val listen :
  ?capture:bool ->
  ?passive:bool ->
  Dom.event_target ->
  'kind name ->
  ('kind event -> unit) ->
  subscription

val remove : subscription -> unit
(** Remove the exact registration. Repeated removal is safe. *)

val keydown : [ `Keyboard ] name
val keyup : [ `Keyboard ] name
val mousedown : [ `Mouse ] name
val click : [ `Mouse ] name
val mousemove : [ `Mouse ] name
val mouseleave : [ `Mouse ] name
val mouseup : [ `Mouse ] name
val pointerdown : [ `Mouse ] name
val pointermove : [ `Mouse ] name
val pointerleave : [ `Mouse ] name
val touchstart : [ `Touch ] name
val touchmove : [ `Touch ] name
val touchend : [ `Touch ] name
val touchcancel : [ `Touch ] name
val focus : [ `Plain ] name
val blur : [ `Plain ] name
val scroll : [ `Plain ] name
val resize : [ `Plain ] name
val selectionchange : [ `Plain ] name
val beforeinput : [ `Text_input ] name
val input : [ `Text_input ] name
val compositionstart : [ `Composition ] name
val compositionupdate : [ `Composition ] name
val compositionend : [ `Composition ] name
val copy : [ `Clipboard ] name
val cut : [ `Clipboard ] name
val paste : [ `Clipboard ] name
val dragstart : [ `Drag ] name
val dragend : [ `Drag ] name
val dragover : [ `Drag ] name
val dragleave : [ `Drag ] name
val drop : [ `Drag ] name
val plain : string -> [ `Plain ] name
val target : 'kind event -> Dom.event_target option
val default_prevented : 'kind event -> bool
val prevent_default : 'kind event -> unit
val stop_propagation : 'kind event -> unit
val stop_immediate_propagation : 'kind event -> unit

type modifiers = { alt : bool; ctrl : bool; meta : bool; shift : bool }

val modifiers : [< `Keyboard | `Mouse | `Touch | `Drag ] event -> modifiers
val key : [ `Keyboard ] event -> Utf16.t
val code : [ `Keyboard ] event -> string
val key_code : [ `Keyboard ] event -> int
val repeat : [ `Keyboard ] event -> bool
val is_composing : [< `Keyboard | `Text_input ] event -> bool

type mouse = { x : float; y : float; button : int; buttons : int; detail : int }

val mouse : [< `Mouse | `Drag ] event -> mouse
val related_target : [< `Mouse | `Drag ] event -> Dom.event_target option

type touches
type touch

val target_touches : [ `Touch ] event -> touches
val touch_count : touches -> int
val touch_at : touches -> int -> touch option
val touch_x : touch -> float
val touch_y : touch -> float
val input_type : [ `Text_input ] event -> string
val input_data : [ `Text_input ] event -> Utf16.t option
val target_ranges : [ `Text_input ] event -> Dom.dom_range array
val composition_data : [ `Composition ] event -> Utf16.t

type transfer
type files
type file

val clipboard_data : [ `Clipboard ] event -> transfer option
val drag_data : [ `Drag ] event -> transfer option
val input_transfer : [ `Text_input ] event -> transfer option
val get_data : transfer -> mime:string -> Utf16.t
val set_data : transfer -> mime:string -> Utf16.t -> unit
val allow_copy_move : transfer -> unit
val files : transfer -> files
val file_count : files -> int
val file_at : files -> int -> file option
val read_file : file -> Utf16.t Js.Promise.t
