(* Browser host primitives corresponding to dom.ts in @codemirror/view.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

type document
type window
type node
type element
type text
type shadow_root
type event_target

type root = Document of document | Shadow_root of shadow_root
type point = { node : node; offset : int }
type dom_range = { start : point; end_ : point }

type global
type node_list

external global : global = "globalThis"
external document_property : global -> document option = "document"
[@@mel.get] [@@mel.return undefined_to_opt]
let global_document () = document_property global

external window : document -> window option = "defaultView"
[@@mel.get] [@@mel.return null_to_opt]
external body : document -> element option = "body"
[@@mel.get] [@@mel.return null_to_opt]
external owner_document : node -> document option = "ownerDocument"
[@@mel.get] [@@mel.return null_to_opt]
external shadow_document : shadow_root -> document = "ownerDocument" [@@mel.get]
let document_of_root = function
  | Document document -> document
  | Shadow_root shadow -> shadow_document shadow

external query_document : document -> string -> element option = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]
external query_shadow : shadow_root -> string -> element option = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]
let query_selector root selector =
  match root with
  | Document document -> query_document document selector
  | Shadow_root shadow -> query_shadow shadow selector

external node_of_document : document -> node = "%identity"
external node_of_element : element -> node = "%identity"
external node_of_text : text -> node = "%identity"
external node_of_shadow_root : shadow_root -> node = "%identity"
external target_of_node : node -> event_target = "%identity"
external target_of_window : window -> event_target = "%identity"
external target_as_node : event_target -> node = "%identity"
external target_node_type : event_target -> int option = "nodeType"
[@@mel.get] [@@mel.return undefined_to_opt]

let node_of_target target =
  match target_node_type target with
  | Some kind when kind >= 1 && kind <= 12 -> Some (target_as_node target)
  | _ -> None

external element_of_node : node -> element = "%identity"
external text_of_node : node -> text = "%identity"
external document_of_node : node -> document = "%identity"
external shadow_of_node : node -> shadow_root = "%identity"
external node_type : node -> int = "nodeType" [@@mel.get]

let as_element node = if node_type node = 1 then Some (element_of_node node) else None
let as_text node = if node_type node = 3 then Some (text_of_node node) else None

external parent : node -> node option = "parentNode"
[@@mel.get] [@@mel.return null_to_opt]
external first_child : node -> node option = "firstChild"
[@@mel.get] [@@mel.return null_to_opt]
external next_sibling : node -> node option = "nextSibling"
[@@mel.get] [@@mel.return null_to_opt]
external previous_sibling : node -> node option = "previousSibling"
[@@mel.get] [@@mel.return null_to_opt]
external assigned_slot : node -> node option = "assignedSlot"
[@@mel.get] [@@mel.return nullable]
external shadow_host : shadow_root -> element option = "host"
[@@mel.get] [@@mel.return undefined_to_opt]

let composed_parent node =
  if node_type node = 11 then
    Option.map node_of_element (shadow_host (shadow_of_node node))
  else
    match assigned_slot node with
    | Some _ as slot -> slot
    | None -> parent node

let rec root node =
  match node_type node with
  | 9 -> Some (Document (document_of_node node))
  | 11 ->
      let shadow = shadow_of_node node in
      Option.map (fun _ -> Shadow_root shadow) (shadow_host shadow)
  | _ ->
      (match assigned_slot node with
       | Some slot -> root slot
       | None -> match parent node with None -> None | Some parent -> root parent)

external children : node -> node_list = "childNodes" [@@mel.get]
external node_list_length : node_list -> int = "length" [@@mel.get]
external node_list_get : node_list -> int -> node option = "item"
[@@mel.send] [@@mel.return null_to_opt]
let child_count node = node_list_length (children node)
let child_at node index = node_list_get (children node) index

let same_node left right = left == right
external contains : node -> node -> bool = "contains" [@@mel.send]
external node_name : node -> string = "nodeName" [@@mel.get]
external text_length : text -> int = "length" [@@mel.get]
let max_offset node =
  match as_text node with
  | Some text -> text_length text
  | None -> child_count node

external create_element : document -> string -> element = "createElement" [@@mel.send]
external create_text : document -> Utf16.t -> text = "createTextNode" [@@mel.send]
external text : text -> Utf16.t = "data" [@@mel.get]
external set_text : text -> Utf16.t -> unit = "data" [@@mel.set]
external append_child : node -> node -> unit = "appendChild" [@@mel.send]
external insert : node -> node -> node Js.null -> unit = "insertBefore" [@@mel.send]
let insert_before parent node ~before = insert parent node (Js.Null.fromOption before)
external remove_child : node -> node -> unit = "removeChild" [@@mel.send]
external set_attribute : element -> string -> Js.String.t -> unit = "setAttribute" [@@mel.send]
external remove_attribute : element -> string -> unit = "removeAttribute" [@@mel.send]

external active_in_document : document -> element option = "activeElement"
[@@mel.get] [@@mel.return null_to_opt]
external active_in_shadow : shadow_root -> element option = "activeElement"
[@@mel.get] [@@mel.return null_to_opt]
let active_element = function
  | Document document -> active_in_document document
  | Shadow_root shadow -> active_in_shadow shadow

external has_focus : document -> bool = "hasFocus" [@@mel.send]
external focus_options : preventScroll:bool -> < preventScroll : bool > Js.t = "" [@@mel.obj]
external do_focus : element -> < preventScroll : bool > Js.t -> unit = "focus" [@@mel.send]
let focus ?(prevent_scroll = false) element =
  do_focus element (focus_options ~preventScroll:prevent_scroll)

external blur : element -> unit = "blur" [@@mel.send]
external scroll_left : element -> float = "scrollLeft" [@@mel.get]
external scroll_top : element -> float = "scrollTop" [@@mel.get]
external set_scroll_left : element -> float -> unit = "scrollLeft" [@@mel.set]
external set_scroll_top : element -> float -> unit = "scrollTop" [@@mel.set]
