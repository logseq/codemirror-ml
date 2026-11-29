(* Browser transport corresponding to input.ts in @codemirror/view.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

type 'kind event
type 'kind name = string
type subscription = { mutable remove_listener : (unit -> unit) option }
type listener_options

external options : capture:bool -> passive:bool -> listener_options = ""
[@@mel.obj]

external add :
  Dom.event_target ->
  'kind name ->
  ('kind event -> unit) ->
  listener_options ->
  unit = "addEventListener"
[@@mel.send]

external unlisten :
  Dom.event_target -> 'kind name -> ('kind event -> unit) -> bool -> unit
  = "removeEventListener"
[@@mel.send]

let listen ?(capture = false) ?(passive = false) target name handler =
  (* A distinct callback makes each subscription independently removable. *)
  let subscription = { remove_listener = None } in
  let callback event =
    if Option.is_some subscription.remove_listener then handler event
  in
  add target name callback (options ~capture ~passive);
  subscription.remove_listener <-
    Some (fun () -> unlisten target name callback capture);
  subscription

let remove subscription =
  match subscription.remove_listener with
  | None -> ()
  | Some remove_listener ->
      subscription.remove_listener <- None;
      remove_listener ()

let keydown = "keydown"
let keyup = "keyup"
let mousedown = "mousedown"
let click = "click"
let mousemove = "mousemove"
let mouseleave = "mouseleave"
let mouseup = "mouseup"
let pointerdown = "pointerdown"
let pointermove = "pointermove"
let pointerleave = "pointerleave"
let touchstart = "touchstart"
let touchmove = "touchmove"
let touchend = "touchend"
let touchcancel = "touchcancel"
let focus = "focus"
let blur = "blur"
let scroll = "scroll"
let resize = "resize"
let selectionchange = "selectionchange"
let beforeinput = "beforeinput"
let input = "input"
let compositionstart = "compositionstart"
let compositionupdate = "compositionupdate"
let compositionend = "compositionend"
let copy = "copy"
let cut = "cut"
let paste = "paste"
let dragstart = "dragstart"
let dragend = "dragend"
let dragover = "dragover"
let dragleave = "dragleave"
let drop = "drop"
let plain name = name

external target : 'kind event -> Dom.event_target option = "target"
[@@mel.get] [@@mel.return null_to_opt]

external default_prevented : 'kind event -> bool = "defaultPrevented"
[@@mel.get]

external prevent_default : 'kind event -> unit = "preventDefault" [@@mel.send]
external stop_propagation : 'kind event -> unit = "stopPropagation" [@@mel.send]

external stop_immediate_propagation : 'kind event -> unit
  = "stopImmediatePropagation"
[@@mel.send]

type modifiers = { alt : bool; ctrl : bool; meta : bool; shift : bool }

external alt_key : 'kind event -> bool = "altKey" [@@mel.get]
external ctrl_key : 'kind event -> bool = "ctrlKey" [@@mel.get]
external meta_key : 'kind event -> bool = "metaKey" [@@mel.get]
external shift_key : 'kind event -> bool = "shiftKey" [@@mel.get]

let modifiers event =
  {
    alt = alt_key event;
    ctrl = ctrl_key event;
    meta = meta_key event;
    shift = shift_key event;
  }

external key : [ `Keyboard ] event -> Utf16.t = "key" [@@mel.get]
external code : [ `Keyboard ] event -> string = "code" [@@mel.get]
external key_code : [ `Keyboard ] event -> int = "keyCode" [@@mel.get]
external repeat : [ `Keyboard ] event -> bool = "repeat" [@@mel.get]

external is_composing : [< `Keyboard | `Text_input ] event -> bool
  = "isComposing"
[@@mel.get]

type mouse = { x : float; y : float; button : int; buttons : int; detail : int }

external client_x : 'kind event -> float = "clientX" [@@mel.get]
external client_y : 'kind event -> float = "clientY" [@@mel.get]
external button : 'kind event -> int = "button" [@@mel.get]
external buttons : 'kind event -> int = "buttons" [@@mel.get]
external detail : 'kind event -> int = "detail" [@@mel.get]

external related_target : [< `Mouse | `Drag ] event -> Dom.event_target option
  = "relatedTarget"
[@@mel.get] [@@mel.return null_to_opt]

let mouse event =
  {
    x = client_x event;
    y = client_y event;
    button = button event;
    buttons = buttons event;
    detail = detail event;
  }

type touches
type touch

external target_touches : [ `Touch ] event -> touches = "targetTouches"
[@@mel.get]

external touch_count : touches -> int = "length" [@@mel.get]

external touch_at : touches -> int -> touch option = "item"
[@@mel.send] [@@mel.return null_to_opt]

external touch_x : touch -> float = "clientX" [@@mel.get]
external touch_y : touch -> float = "clientY" [@@mel.get]

type static_range

external input_type : [ `Text_input ] event -> string = "inputType" [@@mel.get]

external input_data : [ `Text_input ] event -> Utf16.t option = "data"
[@@mel.get] [@@mel.return null_to_opt]

external get_target_ranges : [ `Text_input ] event -> static_range array
  = "getTargetRanges"
[@@mel.send]

external ranges_method : [ `Text_input ] event -> (unit -> unit) option
  = "getTargetRanges"
[@@mel.get] [@@mel.return nullable]

external start_node : static_range -> Dom.node = "startContainer" [@@mel.get]
external start_offset : static_range -> int = "startOffset" [@@mel.get]
external end_node : static_range -> Dom.node = "endContainer" [@@mel.get]
external end_offset : static_range -> int = "endOffset" [@@mel.get]

let target_ranges event =
  match ranges_method event with
  | None -> [||]
  | Some _ ->
      Array.map
        (fun range ->
          {
            Dom.start = { node = start_node range; offset = start_offset range };
            end_ = { node = end_node range; offset = end_offset range };
          })
        (get_target_ranges event)

external composition_data : [ `Composition ] event -> Utf16.t = "data"
[@@mel.get]

type transfer
type files
type file

external clipboard_data : [ `Clipboard ] event -> transfer option
  = "clipboardData"
[@@mel.get] [@@mel.return nullable]

external drag_data : [ `Drag ] event -> transfer option = "dataTransfer"
[@@mel.get] [@@mel.return nullable]

external input_transfer : [ `Text_input ] event -> transfer option
  = "dataTransfer"
[@@mel.get] [@@mel.return nullable]

external get_data : transfer -> mime:string -> Utf16.t = "getData" [@@mel.send]

external set_data : transfer -> mime:string -> Utf16.t -> unit = "setData"
[@@mel.send]

external set_effect_allowed : transfer -> string -> unit = "effectAllowed"
[@@mel.set]

let allow_copy_move transfer = set_effect_allowed transfer "copyMove"

external files : transfer -> files = "files" [@@mel.get]
external file_count : files -> int = "length" [@@mel.get]

external file_at : files -> int -> file option = "item"
[@@mel.send] [@@mel.return null_to_opt]

external read_file : file -> Utf16.t Js.Promise.t = "text" [@@mel.send]
