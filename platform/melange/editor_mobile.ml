(* Based on browser.ts, input.ts and docview.ts in @codemirror/view.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

type navigator

external navigator : Dom.window -> navigator = "navigator" [@@mel.get]
external user_agent : navigator -> string = "userAgent" [@@mel.get]
external platform : navigator -> string = "platform" [@@mel.get]
external vendor : navigator -> string = "vendor" [@@mel.get]
external touch_points : navigator -> int = "maxTouchPoints" [@@mel.get]

let window content =
  Option.bind (Dom.owner_document (Dom.node_of_element content)) Dom.window

let android = Js.Re.fromString {|Android\b|}
let chrome = Js.Re.fromString {|Chrome/(\d+)|}
let mac = Js.Re.fromString "Mac"
let apple_vendor = Js.Re.fromString "Apple Computer"
let mobile = Js.Re.fromString {|Mobile/\w+|}

let chrome_version agent =
  match Js.Re.exec ~str:agent chrome with
  | Some matched ->
      Option.bind
        (Js.Nullable.toOption (Js.Re.captures matched).(1))
        int_of_string_opt
  | None -> None

let supports_edit_context content ~android_only =
  match window content with
  | None -> false
  | Some window ->
      let agent = user_agent (navigator window) in
      ((not android_only) || Js.Re.test ~str:agent android)
      && Option.fold ~none:true
           ~some:(fun version -> version >= 126)
           (chrome_version agent)
      && Edit_context.supported content

let mac_or_android content =
  match window content with
  | None -> false
  | Some window ->
      let nav = navigator window in
      let agent = user_agent nav in
      Js.Re.test ~str:agent android
      || Js.Re.test ~str:(platform nav) mac
      || Js.Re.test ~str:(vendor nav) apple_vendor
         && (Js.Re.test ~str:agent mobile || touch_points nav > 2)

external set_timeout : Dom.window -> (unit -> unit) -> int -> int = "setTimeout"
[@@mel.send]

external clear_timeout : Dom.window -> int -> unit = "clearTimeout" [@@mel.send]

external assigned_slot : Dom.node -> Dom.node option = "assignedSlot"
[@@mel.get] [@@mel.return nullable]

external content_editable : Dom.element -> string option = "contentEditable"
[@@mel.get] [@@mel.return undefined_to_opt]

type t = {
  content : Dom.element;
  window : Dom.window;
  flush_selection : unit -> unit;
  mutable timer : int option;
  mutable needs_flush : bool;
  mutable disposed : bool;
}

let create ~content ~flush_selection () =
  Option.bind (window content) (fun window ->
      let agent = user_agent (navigator window) in
      if Js.Re.test ~str:agent android && Option.is_some (chrome_version agent)
      then
        Some
          {
            content;
            window;
            flush_selection;
            timer = None;
            needs_flush = false;
            disposed = false;
          }
      else None)

let cancel t =
  Option.iter (clear_timeout t.window) t.timer;
  t.timer <- None

let end_selection t =
  cancel t;
  if t.needs_flush then (
    t.needs_flush <- false;
    t.flush_selection ())

let touch_cancel t =
  if not t.disposed then (
    cancel t;
    t.timer <- Some (set_timeout t.window (fun () -> end_selection t) 1000))

let selection_changed t = if Option.is_some t.timer then touch_cancel t

let defer_selection_write t =
  let deferred = Option.is_some t.timer in
  if deferred then t.needs_flush <- true;
  deferred

let before_selection_write t ~dom_focus =
  let content = Dom.node_of_element t.content in
  let rec in_uneditable node =
    (not (Dom.same_node node content))
    && (Option.bind (Dom.as_element node) content_editable = Some "false"
       || Option.fold ~none:false ~some:in_uneditable
            (match assigned_slot node with
            | Some _ as slot -> slot
            | None -> Dom.parent node))
  in
  let is_focused =
    match Option.bind (Dom.root content) Dom.active_element with
    | Some element -> Dom.same_node content (Dom.node_of_element element)
    | None -> false
  in
  if
    (not t.disposed) && is_focused
    && Option.fold dom_focus ~none:false ~some:(fun node ->
        Dom.contains content node && in_uneditable node)
  then (
    Dom.blur t.content;
    Dom.focus ~prevent_scroll:true t.content)

let destroy t =
  t.disposed <- true;
  t.needs_flush <- false;
  cancel t
