(* Browser API described in editcontext.d.ts in @codemirror/view.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

type t
type constructor
type options

external constructor : Dom.window -> constructor option = "EditContext"
[@@mel.get] [@@mel.return undefined_to_opt]

let constructor_of_element element =
  let document = Dom.owner_document (Dom.node_of_element element) in
  Option.bind (Option.bind document Dom.window) constructor

let supported element = Option.is_some (constructor_of_element element)

external options :
  text:Utf16.t -> selectionStart:int -> selectionEnd:int -> options = "" [@@mel.obj]
let construct : constructor -> options -> t =
  [%mel.raw {|(constructor, options) => new constructor(options)|}]

let create element ~text ~anchor ~head =
  Option.map
    (fun constructor -> construct constructor (options ~text ~selectionStart:anchor ~selectionEnd:head))
    (constructor_of_element element)

external set_context : Dom.element -> t Js.null -> unit = "editContext" [@@mel.set]
external element_context : Dom.element -> t option = "editContext"
[@@mel.get] [@@mel.return nullable]
let attach element context = set_context element (Js.Null.return context)

let detach element context =
  match element_context element with
  | Some current when current == context -> set_context element Js.Null.empty
  | _ -> ()

external text : t -> Utf16.t = "text" [@@mel.get]
external selection_start : t -> int = "selectionStart" [@@mel.get]
external selection_end : t -> int = "selectionEnd" [@@mel.get]
let selection context = selection_start context, selection_end context

external update_text : t -> from:int -> to_:int -> Utf16.t -> unit = "updateText" [@@mel.send]
external update_selection : t -> anchor:int -> head:int -> unit = "updateSelection" [@@mel.send]
external update_control_bounds : t -> Geometry.rect -> unit = "updateControlBounds" [@@mel.send]
external update_selection_bounds : t -> Geometry.rect -> unit = "updateSelectionBounds" [@@mel.send]
external update_character_bounds : t -> from:int -> Geometry.rect array -> unit = "updateCharacterBounds"
[@@mel.send]

type text_update = { from : int; to_ : int; text : Utf16.t; anchor : int; head : int }
type format

external format_start : format -> int = "rangeStart" [@@mel.get]
external format_end : format -> int = "rangeEnd" [@@mel.get]
let format_range format = format_start format, format_end format

external underline_style : format -> string = "underlineStyle" [@@mel.get]
external underline_thickness : format -> string = "underlineThickness" [@@mel.get]

type handlers = {
  text_update : text_update -> unit;
  format_update : format array -> unit;
  character_bounds_update : from:int -> to_:int -> unit;
  composition_start : unit -> unit;
  composition_end : unit -> unit;
}

type subscription = Input.subscription list
type event = [ `Plain ] Input.event
external target : t -> Dom.event_target = "%identity"
external update_start : event -> int = "updateRangeStart" [@@mel.get]
external update_end : event -> int = "updateRangeEnd" [@@mel.get]
external update_data : event -> Utf16.t = "text" [@@mel.get]
external update_anchor : event -> int = "selectionStart" [@@mel.get]
external update_head : event -> int = "selectionEnd" [@@mel.get]
external formats : event -> format array = "getTextFormats" [@@mel.send]
external bounds_start : event -> int = "rangeStart" [@@mel.get]
external bounds_end : event -> int = "rangeEnd" [@@mel.get]

let listen context handlers =
  let on name callback = Input.listen (target context) (Input.plain name) callback in
  [ on "textupdate" (fun event ->
      handlers.text_update
        { from = update_start event; to_ = update_end event; text = update_data event;
          anchor = update_anchor event; head = update_head event });
    on "textformatupdate" (fun event -> handlers.format_update (formats event));
    on "characterboundsupdate" (fun event ->
      handlers.character_bounds_update ~from:(bounds_start event) ~to_:(bounds_end event));
    on "compositionstart" (fun _ -> handlers.composition_start ());
    on "compositionend" (fun _ -> handlers.composition_end ()) ]

let remove = List.iter Input.remove
