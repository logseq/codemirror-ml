(* Based on dom.ts and docview.ts in @codemirror/view.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

type t
type direction = Forward | Backward
type snapshot = { anchor : Dom.point; focus : Dom.point }
type range

external document_selection : Dom.document -> t option = "getSelection"
[@@mel.send] [@@mel.return null_to_opt]
external shadow_selection : Dom.shadow_root -> t option = "getSelection"
[@@mel.send] [@@mel.return null_to_opt]
external shadow_method : Dom.shadow_root -> (unit -> unit) option = "getSelection"
[@@mel.get] [@@mel.return nullable]

let get = function
  | Dom.Shadow_root shadow when Option.is_some (shadow_method shadow) ->
      shadow_selection shadow
  | root -> document_selection (Dom.document_of_root root)

external anchor_node : t -> Dom.node option = "anchorNode"
[@@mel.get] [@@mel.return null_to_opt]
external focus_node : t -> Dom.node option = "focusNode"
[@@mel.get] [@@mel.return null_to_opt]
external anchor_offset : t -> int = "anchorOffset" [@@mel.get]
external focus_offset : t -> int = "focusOffset" [@@mel.get]

let read selection =
  match anchor_node selection, focus_node selection with
  | Some anchor, Some focus ->
      Some
        { anchor = { node = anchor; offset = min (anchor_offset selection) (Dom.max_offset anchor) };
          focus = { node = focus; offset = min (focus_offset selection) (Dom.max_offset focus) } }
  | _ -> None

let is_inside element selection =
  try
    let container = Dom.node_of_element element and anchor = selection.anchor.node in
    Dom.same_node container anchor
    ||
    match Dom.as_element anchor with
    | Some _ -> Dom.contains container anchor
    | None -> Option.fold ~none:false ~some:(Dom.contains container) (Dom.parent anchor)
  with Js.Exn.Error _ -> false

external do_collapse : t -> Dom.node -> int -> unit = "collapse" [@@mel.send]
external extend : t -> Dom.node -> int -> unit = "extend" [@@mel.send]
external extend_method : t -> (unit -> unit) option = "extend"
[@@mel.get] [@@mel.return nullable]
external clear : t -> unit = "removeAllRanges" [@@mel.send]
external add_range : t -> range -> unit = "addRange" [@@mel.send]
external new_range : Dom.document -> range = "createRange" [@@mel.send]
external set_start : range -> Dom.node -> int -> unit = "setStart" [@@mel.send]
external set_end : range -> Dom.node -> int -> unit = "setEnd" [@@mel.send]

let collapse selection (point : Dom.point) = do_collapse selection point.node point.offset

let set selection ~direction ~(anchor : Dom.point) ~(focus : Dom.point) =
  if Dom.same_node anchor.node focus.node && anchor.offset = focus.offset then
    collapse selection anchor
  else if Option.is_some (extend_method selection) then (
    collapse selection anchor;
    (* Safari can ignore collapse in a hidden editor and then throw here. *)
    try extend selection focus.node focus.offset with Js.Exn.Error _ -> ())
  else
    let first, last =
      match direction with Forward -> anchor, focus | Backward -> focus, anchor
    in
    match Dom.owner_document first.node with
    | None -> invalid_arg "Selection.set: point has no owner document"
    | Some document ->
        let range = new_range document in
        set_end range last.node last.offset;
        set_start range first.node first.offset;
        clear selection;
        add_range selection range
