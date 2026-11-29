(* Based on @codemirror/view 6.44.2 (139478818ccfd18b2625d3b6a7e5449087065225),
   src/input.ts and src/browser.ts.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor_view = View.Editor_view
module Clipboard = View.Clipboard

type navigator
type document_set
type file_reader

external navigator : Dom.window -> navigator = "navigator" [@@mel.get]
external user_agent : navigator -> string = "userAgent" [@@mel.get]
external vendor : navigator -> string = "vendor" [@@mel.get]
external platform : navigator -> string = "platform" [@@mel.get]
external max_touch_points : navigator -> int = "maxTouchPoints" [@@mel.get]

external document_mode : Dom.document -> int option = "documentMode"
[@@mel.get] [@@mel.return undefined_to_opt]

external make_document_set : unit -> document_set = "WeakSet" [@@mel.new]

external has_document : document_set -> Dom.document -> bool = "has"
[@@mel.send]

external add_document : document_set -> Dom.document -> unit = "add"
[@@mel.send]

external timeout : Dom.window -> (unit -> unit) -> int -> int = "setTimeout"
[@@mel.send]

external clear_timeout : Dom.window -> int -> unit = "clearTimeout" [@@mel.send]
external value : Dom.element -> Utf16.t = "value" [@@mel.get]
external set_value : Dom.element -> Utf16.t -> unit = "value" [@@mel.set]
external select : Dom.element -> unit = "select" [@@mel.send]
external draggable : Dom.element -> bool = "draggable" [@@mel.get]
external clear_data : Input.transfer -> unit = "clearData" [@@mel.send]
external create_reader : unit -> file_reader = "FileReader" [@@mel.new]
external reader_result : file_reader -> Utf16.t = "result" [@@mel.get]
external on_load : file_reader -> (unit -> unit) -> unit = "onload" [@@mel.set]

external on_error : file_reader -> (unit -> unit) -> unit = "onerror"
[@@mel.set]

external read_as_text : file_reader -> Input.file -> unit = "readAsText"
[@@mel.send]

let browser_version user_agent pattern =
  Option.bind (Js.Re.exec ~str:user_agent pattern) (fun matched ->
      Option.bind
        (Js.Nullable.toOption (Js.Re.captures matched).(1))
        int_of_string_opt)

let browser_details document window =
  let nav = navigator window in
  let ua = user_agent nav in
  let ie =
    if Js.Re.test ~str:ua [%re "/MSIE \\d/"] then
      Some (Option.value (document_mode document) ~default:6)
    else
      match
        browser_version ua [%re "/Trident\\/(?:[7-9]|\\d{2,})\\..*rv:(\\d+)/"]
      with
      | Some _ as version -> version
      | None -> browser_version ua [%re "/Edge\\/(\\d+)/"]
  in
  let ios =
    ie = None
    && Js.Re.test ~str:(vendor nav) [%re "/Apple Computer/"]
    && (Js.Re.test ~str:ua [%re "/Mobile\\/\\w+/"] || max_touch_points nav > 2)
  in
  let webkit =
    Option.value
      (browser_version ua [%re "/\\bAppleWebKit\\/(\\d+)/"])
      ~default:0
  in
  let broken_clipboard =
    Option.fold ~none:false ~some:(fun version -> version < 15) ie
    || (ios && webkit < 604)
  in
  let mac = ios || Js.Re.test ~str:(platform nav) [%re "/Mac/"] in
  let gecko = ie = None && Js.Re.test ~str:ua [%re "/gecko\\/\\d+/i"] in
  (broken_clipboard, mac, gecko)

let firefox_documents = lazy (make_document_set ())

let enable_firefox_copy_cut document =
  let seen = Lazy.force firefox_documents in
  if not (has_document seen document) then (
    add_document seen document;
    let target = Dom.target_of_node (Dom.node_of_document document) in
    (* Register at document level so Firefox sends collapsed-selection events. *)
    ignore (Input.listen target Input.copy (fun _ -> ()));
    ignore (Input.listen target Input.cut (fun _ -> ())))

(* The linewise clipboard marker follows copies across editors in this runtime. *)
let marker = ref Clipboard.empty_marker
let drag_moves_selection = State.Facet.define_list ()

type capture = { node : Dom.node; window : Dom.window; timer : int }

type t = {
  root : Dom.root;
  editor : Dom.element;
  content : Dom.element;
  view : Editor_view.t;
  flush : unit -> unit;
  draggable_widget : Dom.node -> Clipboard.span option;
  position : View.View_host.point -> int option;
  broken_clipboard : bool;
  mac : bool;
  mutable captures : capture list;
  mutable source : State.Selection_range.t option;
  mutable destroyed : bool;
}

let create ~root ~editor ~content ~view ~flush
    ?(draggable_widget = fun _ -> None)
    ?(position = Editor_view.pos_at_coords ~precise:false view) () =
  let document = Dom.document_of_root root in
  let broken_clipboard, mac, gecko =
    match Dom.window document with
    | None -> (false, false, false)
    | Some window -> browser_details document window
  in
  if gecko then enable_firefox_copy_cut document;
  {
    root;
    editor;
    content;
    view;
    flush;
    draggable_widget;
    position;
    broken_clipboard;
    mac;
    captures = [];
    source = None;
    destroyed = false;
  }

let live t = not (t.destroyed || Editor_view.destroyed t.view)
let state t = Editor_view.state t.view
let dispatch t transaction = ignore (Editor_view.dispatch t.view transaction)
let to_state value = State.Utf16.of_code_units (Utf16.to_code_units value)

let to_browser value =
  match Utf16.of_code_units (State.Utf16.to_code_units value) with
  | Ok text -> text
  | Error _ -> assert false

let detach node =
  Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node)

let is_dragging t = live t && Option.is_some t.source
let cancel_drag t = t.source <- None

let destroy t =
  t.destroyed <- true;
  cancel_drag t;
  List.iter
    (fun capture ->
      clear_timeout capture.window capture.timer;
      detach capture.node)
    t.captures;
  t.captures <- []

let update t changes =
  t.source <-
    Option.map (fun source -> Clipboard.map_drag_source source changes) t.source

let capture t text finish =
  let document = Dom.document_of_root t.root in
  match (Dom.parent (Dom.node_of_element t.editor), Dom.window document) with
  | Some parent, Some window ->
      let target = Dom.create_element document "textarea" in
      let node = Dom.node_of_element target in
      Dom.set_attribute target "style"
        "position: fixed; left: -10000px; top: 10px";
      Dom.append_child parent node;
      Option.iter (set_value target) text;
      let timer =
        timeout window
          (fun () ->
            t.captures <-
              List.filter
                (fun capture -> not (Dom.same_node node capture.node))
                t.captures;
            if not (live t) then detach node
            else
              match text with
              | Some _ ->
                  detach node;
                  Editor_view.focus t.view
              | None ->
                  Editor_view.focus t.view;
                  detach node;
                  finish (value target))
          50
      in
      t.captures <- { node; window; timer } :: t.captures;
      Dom.focus target;
      if live t && Option.is_some text then select target
  | _ -> ()

let clipboard_data t event =
  if t.broken_clipboard then None else Input.clipboard_data event

external transfer_types : Input.transfer -> string array = "types" [@@mel.get]

let paste_payload event : Clipboard.paste_payload =
  match Input.clipboard_data event with
  | None -> Clipboard_unavailable
  | Some data ->
      let types = transfer_types data in
      let read mime =
        if Array.exists (String.equal mime) types then
          Some (to_state (Input.get_data data ~mime))
        else None
      in
      Clipboard_data { plain = read "text/plain"; uri_list = read "text/uri-list" }

let owns_selection t =
  try
    Option.fold ~none:false
      ~some:(Selection.is_inside t.content)
      (Option.bind (Selection.get t.root) Selection.read)
  with Js.Exn.Error _ -> false

let copy_or_cut action t event =
  if not (live t) then false
  else
    match
      Clipboard.copy (state t) ~owns_selection:(owns_selection t) action
    with
    | Copy_unhandled -> false
    | Copied { text; marker = next_marker; cut } -> (
        marker := next_marker;
        Option.iter (dispatch t) cut;
        let text = to_browser text in
        match clipboard_data t event with
        | Some data ->
            clear_data data;
            Input.set_data data ~mime:"text/plain" text;
            true
        | None ->
            if live t then capture t (Some text) (fun _ -> ());
            false)

let copy = copy_or_cut Clipboard.Copy
let cut = copy_or_cut Clipboard.Cut

let paste_data t (payload : Clipboard.paste_payload) =
  if not (live t) then false
  else
    let payload = if t.broken_clipboard then Clipboard.Clipboard_unavailable else payload in
    match Clipboard.paste (state t) ~marker:!marker payload with
    | Paste_consumed -> true
    | Pasted transaction ->
        dispatch t transaction;
        true
    | Capture_paste ->
        capture t None (fun raw ->
            dispatch t
              (Clipboard.complete_paste (state t) ~marker:!marker (to_state raw)));
        false

let paste t event =
  if not (live t) then false
  else if State.Editor_state.read_only (state t) then true
  else (
    t.flush ();
    if live t then
      paste_data t
        (if t.broken_clipboard then Clipboard_unavailable else paste_payload event)
    else true)

let dragstart t event =
  if live t then (
    let transfer = Input.drag_data event in
    let widget =
      Option.bind
        (Option.bind (Input.target event) Dom.node_of_target)
        (fun node ->
          match Dom.as_element node with
          | Some element when draggable element -> t.draggable_widget node
          | _ -> None)
    in
    let drag =
      Clipboard.start_drag (state t) ~draggable_widget:widget
        ~transfer_available:(Option.is_some transfer)
    in
    t.source <- Some drag.source;
    match (transfer, drag.transfer_text) with
    | Some transfer, Some text ->
        Input.set_data transfer ~mime:"Text" (to_browser text);
        Input.allow_copy_move transfer
    | _ -> ());
  false

let dragend t _ =
  cancel_drag t;
  false

let dragover _ _ = false
let dragleave _ _ = false

let should_move t event =
  match State.Editor_state.facet (state t) drag_moves_selection with
  | decide :: _ -> decide event
  | [] ->
      let modifiers = Input.modifiers event in
      not (if t.mac then modifiers.alt else modifiers.ctrl)

exception No_drop_position

let position t point state () =
  match t.position point with
  | Some pos
    when 0 <= pos && pos <= State.Text.length (State.Editor_state.doc state) ->
      pos
  | _ -> raise No_drop_position

let commit_drop t transaction =
  Editor_view.focus t.view;
  dispatch t transaction;
  cancel_drag t

let read_file file =
  Js.Promise.make (fun ~resolve ~reject:_ ->
      try
        let reader = create_reader () in
        on_load reader (fun () ->
            (resolve (Some (to_state (reader_result reader))) [@u]));
        on_error reader (fun () -> (resolve None [@u]));
        read_as_text reader file
      with Js.Exn.Error _ -> resolve None [@u])

let read_files t point files =
  let pending = Array.of_list files |> Array.map read_file in
  ignore
    (Js.Promise.all pending
    |> Js.Promise.then_ (fun files ->
        (if live t then
           let current = state t in
           try
             Clipboard.complete_file_drop current
               ~position:(position t point current) (Array.to_list files)
             |> Option.iter (commit_drop t)
           with No_drop_position -> ());
        Js.Promise.resolve ()))

let transfer_contents data =
  let files = Input.files data in
  let rec collect index acc =
    if index < 0 then acc
    else
      let acc =
        match Input.file_at files index with
        | Some file -> file :: acc
        | None -> acc
      in
      collect (index - 1) acc
  in
  match collect (Input.file_count files - 1) [] with
  | [] ->
      let text = Input.get_data data ~mime:"Text" in
      Clipboard.Transfer
        {
          text = (if Utf16.length text = 0 then None else Some (to_state text));
          files = [];
        }
  | files -> Clipboard.Transfer { text = None; files }

let drop t event =
  if not (live t) then false
  else
    match Input.drag_data event with
    | None -> false
    | Some data -> (
        let current = state t in
        if State.Editor_state.read_only current then true
        else
          let mouse = Input.mouse event in
          let point : View.View_host.point = { x = mouse.x; y = mouse.y } in
          try
            match
              Clipboard.drop current ~position:(position t point current)
                ~local_source:t.source
                ~move:(fun () -> should_move t event)
                (transfer_contents data)
            with
            | Drop_unhandled -> false
            | Drop_consumed -> true
            | Read_files files ->
                read_files t point files;
                true
            | Dropped transaction ->
                commit_drop t transaction;
                true
          with No_drop_position -> true)
