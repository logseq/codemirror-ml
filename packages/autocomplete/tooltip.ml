(* Ported from CodeMirror autocomplete 6.20.4 src/tooltip.ts, MIT,
   Marijn Haverbeke and contributors. *)
module S = Codemirror_ml_state
module V = Codemirror_ml_view
module Editor = V.Editor_view
module Overlay = V.Overlay

let text units = Overlay.text16 (S.Utf16.of_code_units units)

let nonempty = function Some units when Array.length units > 0 -> true | _ -> false
let class_attr cls = if cls = "" then [] else ["class", cls]

let label completion highlights =
  let value = S.Utf16.of_code_units (Completion.displayed_label completion) in
  let length = S.Utf16.length value in
  let slice from to_ =
    Overlay.text16 (S.Utf16.sub value from (to_ - from))
  in
  let rec loop start result = function
    | [] -> List.rev (if start < length then slice start length :: result else result)
    | (from, to_) :: rest ->
        let from = max 0 (min length from) and to_ = max 0 (min length to_) in
        let result = if from > start then slice start from :: result else result in
        let match_node =
          Overlay.element ~attrs:["class", "cm-completionMatchedText"] "span"
            (if to_ > from then [slice from to_] else [])
        in
        loop to_ (match_node :: result) rest
  in
  Overlay.element ~attrs:["class", "cm-completionLabel"] "span" (loop 0 [] highlights)

let icon completion =
  let kinds =
    match completion.Completion.kind with
    | None -> []
    | Some value ->
        (match S.Utf16.to_utf8_result (S.Utf16.of_code_units value) with
        | Error _ -> []
        | Ok value ->
            String.map (function '\t' | '\r' | '\n' | '\012' -> ' ' | c -> c) value
            |> String.split_on_char ' '
            |> List.filter_map (fun part ->
                if part = "" then None else Some ("cm-completionIcon-" ^ part)))
  in
  Overlay.element "div" ~attrs:[
    "class", String.concat " " ("cm-completionIcon" :: kinds); "aria-hidden", "true"] []

let content_sources (config : Config.t) =
  let custom = List.map (fun (item : Config.option_content) ->
      item.position, (fun completion _ state view -> item.render completion state view))
    config.add_to_options in
  let defaults =
    [50, (fun completion highlights _ _ -> Some (label completion highlights));
     80, (fun completion _ _ _ ->
       if nonempty completion.Completion.detail then Some
         (Overlay.element "span" ~attrs:["class", "cm-completionDetail"]
            [text (Option.get completion.detail)])
       else None)]
  in
  let defaults =
    if config.icons then (20, (fun completion _ _ _ -> Some (icon completion))) :: defaults
    else defaults
  in
  List.stable_sort (fun (a, _) (b, _) -> Int.compare a b) (custom @ defaults)
  |> List.map snd

let window ~total ~selected ~maximum =
  let maximum = max 1 maximum in
  if total <= maximum then 0, total
  else if selected <= total / 2 then
    let from = selected / maximum * maximum in
    from, min total (from + maximum)
  else
    let to_ = total - (total - selected - 1) / maximum * maximum in
    to_ - maximum, to_

let option_id id index = id ^ "-" ^ string_of_int index
let info_id id = id ^ "-info"

let page_step view (dialog : State.dialog) =
  let config = Config.get (Editor.state view) in
  let from, _ = window ~total:(Array.length dialog.options)
      ~selected:(Option.value ~default:0 dialog.selected)
      ~maximum:config.max_rendered_options in
  match Editor.overlay_rect view ~id:dialog.id,
        Editor.overlay_rect view ~id:(option_id dialog.id from) with
  | Some list, Some row ->
      let height = row.bottom -. row.top in
      let count = (list.bottom -. list.top) /. height in
      if not (Float.is_finite count) || count <= 0. then 1
      else max 2 (int_of_float (min count (float_of_int (Array.length dialog.options))) - 1)
  | _ -> 1

let view_rect (box : Overlay.box) : V.View_host.rect =
  { left = box.left; top = box.top; right = box.right; bottom = box.bottom }

let default_position view ~(list : Overlay.box) ~(option : Overlay.box)
    ~(info : Overlay.box) ~(space : Overlay.box) =
  let rtl = Editor.text_direction view = V.Bidi.Rtl in
  let available_left = list.left -. space.left and available_right = space.right -. list.right in
  let width = info.right -. info.left and height = info.bottom -. info.top in
  let left =
    if rtl then available_left >= min width available_right
    else available_right < min width available_left
  in
  let available = if left then available_left else available_right in
  let side, offset, maximum, class_name =
    if width <= available then
      "top", max space.top (min option.top (space.bottom -. height)) -. list.top,
      min Theme.info_width available, (if left then "left" else "right")
    else
      let maximum = min Theme.info_width
        ((if rtl then list.right else space.right -. list.left) -. Theme.info_margin) in
      let below = space.bottom -. list.bottom in
      let side, offset =
        if below >= height || below > list.top then "top", option.bottom -. list.top
        else "bottom", list.bottom -. option.top
      in
      side, offset, maximum, (if rtl then "left-narrow" else "right-narrow")
  in
  { Overlay.style = Some (Printf.sprintf "%s:%gpx;max-width:%gpx" side offset maximum);
    class_name = Some ("cm-completionInfo-" ^ class_name) }

let position_info view (config : Config.t) selected (layout : Overlay.measured) =
  let hidden = { Overlay.style = Some "top:-1000000px"; class_name = None } in
  match layout.by_id selected with
  | None -> hidden
  | Some row ->
      let list = layout.parent and info = layout.box and space = layout.space in
      if row.top > min space.bottom list.bottom -. 10.
         || row.bottom < max space.top list.top +. 10. then hidden
      else
        match config.position_info with
        | None -> default_position view ~list ~option:row ~info ~space
        | Some position ->
            let result = position view ~list:(view_rect list) ~option:(view_rect row)
                ~info:(view_rect info) ~space:(view_rect space) in
            { Overlay.style = result.style; class_name = result.class_name }

type row = {
  index : int;
  attrs : V.View_attributes.t;
  content : Overlay.node list;
  header : Overlay.node option;
  apply : unit -> bool;
}

type rows = {
  options : (int, Editor.t, Overlay.node) State.ranked array;
  config : Config.t;
  from : int;
  to_ : int;
  id : string;
  values : row list;
}

type rendered = {
  dialog : State.dialog;
  config : Config.t;
  tooltip_class : string;
  list_label : string;
  info : Overlay.node Completion.info_content option;
  overlay : Overlay.t;
}

type presentation = {
  apply_option : Editor.t -> index:int -> bool;
  mutable rows : rows option;
  mutable rendered : rendered option;
  mutable selection : (Overlay.node Completion.info_content option ref *
    Completion.editor_completion) option;
}

let dispose view (content : Overlay.node Completion.info_content option ref) =
  Option.iter (fun content ->
      Option.iter (fun destroy ->
          try destroy () with exn -> Editor.log_exception view "completion info cleanup" exn)
        content.Completion.destroy) !content;
  content := None

let reset view presentation =
  let previous = presentation.selection in
  presentation.selection <- None;
  Option.iter (fun (content, _) -> dispose view content) previous

let select_info view presentation selected =
  match presentation.selection, selected with
  | Some (_, current), Some next when current == next -> ()
  | previous, next ->
      if Option.is_some previous then reset view presentation;
      Option.iter (fun completion ->
          let value = ref None in
          presentation.selection <- Some (value, completion);
          let mounted () =
            match presentation.selection with
            | Some (current, _) -> current == value
            | None -> false
          in
          let state = S.Editor_state.field_opt (Editor.state view) State.field in
          let publish = function
            | Error exn -> Editor.log_exception view "completion info" exn
            | Ok content ->
                if mounted ()
                   && Option.equal ( == ) state
                        (S.Editor_state.field_opt (Editor.state view) State.field)
                then (
                  value := content;
                  Editor.request_measure view)
                else dispose view (ref content)
          in
          try
            match completion.Completion.info with
            | None -> ()
            | Some (Text message) -> value := Some { Completion.node = text message; destroy = None }
            | Some (Render provider) ->
                (match provider completion with
                | Immediate content -> value := content
                | Async start -> start publish)
          with exn -> Editor.log_exception view "completion info" exn) next

let plugin =
  Editor.Plugin.define
    (fun _ apply_option ->
      { apply_option; rows = None; rendered = None; selection = None })
    ~spec:{ V.View_plugin.default_spec with
      destroy = (fun presentation ->
        match presentation.selection with
        | None -> ()
        | Some (content, _) ->
            presentation.selection <- None;
            Option.iter (fun item -> Option.iter (fun destroy -> destroy ()) item.Completion.destroy)
              !content;
            content := None) }

let rows view state presentation (config : Config.t) (dialog : State.dialog) =
  let total = Array.length dialog.options in
  match presentation.rows with
  | Some rows when rows.options == dialog.options && rows.config == config
                   && rows.id = dialog.id
                   && Option.fold ~none:true
                        ~some:(fun selected -> rows.from <= selected && selected < rows.to_)
                        dialog.selected -> rows
  | _ ->
      let from, to_ = window ~total ~selected:(Option.value ~default:0 dialog.selected)
          ~maximum:config.max_rendered_options in
      let render = content_sources config in
      let last_section = ref None in
      let values = List.init (to_ - from) (fun offset ->
          let index = offset + from in
          let { State.completion; highlights; _ } = dialog.options.(index) in
          let header = match completion.section with
          | None -> None
          | Some section ->
              let name = match section with Completion.Name name -> name | Section section -> section.name in
              if (index = from && from <> 0) || !last_section = Some name then None
              else (
                last_section := Some name;
                match section with
                | Section ({ header = Some render; _ } as section) -> Some (render section)
                | _ -> Some (Overlay.element "completion-section" [text name]))
          in
          { index; header; content = List.filter_map
              (fun render -> render completion highlights state view) render;
            attrs = ("role", "option") :: ("id", option_id dialog.id index) ::
              class_attr (config.option_class completion);
            apply = (fun () -> ignore (presentation.apply_option view ~index); true) }) in
      let rows = { options = dialog.options; config; from; to_; id = dialog.id; values } in
      presentation.rows <- Some rows;
      rows

let page view direction index =
  let navigate () =
    ignore (Editor.dispatch_specs view
      [S.Transaction.spec ~effects:[State.set_selected_completion index] ()]);
    true
  in
  Overlay.element ~key:direction ~attrs:["class", "cm-completionPage"; "aria-hidden", "true"]
    ~on_mouse_down:navigate "li" [Overlay.text "···"]

let compose view (dialog : State.dialog) (config : Config.t) rows selected info
    tooltip_class list_label =
  let items = List.concat_map (fun row ->
      let selected = selected = Some row.index in
      let attrs = if not selected then row.attrs else
        ("aria-selected", "true") ::
        (if Option.is_some info then ("aria-describedby", info_id dialog.id) :: row.attrs
         else row.attrs)
      in
      let option = Overlay.element "li" ~key:(string_of_int row.index)
          ~attrs ~reveal:selected ~on_mouse_down:row.apply row.content in
      match row.header with None -> [option] | Some header -> [header; option]) rows.values in
  let incomplete_top = rows.from > 0 and incomplete_bottom = rows.to_ < Array.length rows.options in
  let items = if incomplete_bottom then items @ [page view "next-page" rows.to_] else items in
  let items = if incomplete_top then page view "previous-page" (rows.from - 1) :: items else items in
  let list_class = String.concat " " (List.filter_map Fun.id
      [if incomplete_top then Some "cm-completionListIncompleteTop" else None;
       if incomplete_bottom then Some "cm-completionListIncompleteBottom" else None]) in
  let on_scroll = Option.map (fun _ () -> Editor.request_measure view) info in
  let list = Overlay.element ~key:"list" ~on_mouse_down:(fun () -> true) ?on_scroll
      ~attrs:(["id", dialog.id; "role", "listbox"; "aria-expanded", "true";
               "aria-label", list_label] @ class_attr list_class)
      "ul" items in
  let nodes =
    match selected, info with
    | Some index, Some info ->
        [list; Overlay.element ~key:"info"
          ~attrs:["class", "cm-tooltip cm-completionInfo"; "id", info_id dialog.id]
          ~position:(position_info view config (option_id dialog.id index)) "div" [info.Completion.node]]
    | _ -> [list]
  in
  let cls = if dialog.disabled then
      "cm-tooltip cm-tooltip-autocomplete cm-tooltip-autocomplete-disabled"
    else "cm-tooltip cm-tooltip-autocomplete" in
  let cls =
    if tooltip_class = "" then cls else cls ^ " " ^ tooltip_class
  in
  Overlay.make ~key:dialog.id
    (Tooltip { pos = dialog.anchor; above = dialog.above; strict_side = false; arrow = false })
    (Overlay.element ~attrs:["class", cls] "div" nodes)

let render view presentation (dialog : State.dialog) =
  let state = Editor.state view in
  let config = Config.get state in
  let previous_rows = presentation.rows in
  let rows = rows view state presentation config dialog in
  if not (Option.fold ~none:false ~some:(( == ) rows) previous_rows) then
    reset view presentation;
  let selected = match dialog.selected with
    | Some i when i >= 0 && i < Array.length rows.options -> Some i
    | _ -> None in
  select_info view presentation (Option.map (fun index -> rows.options.(index).completion) selected);
  let info = Option.bind presentation.selection (fun (content, _) -> !content) in
  let tooltip_class = config.tooltip_class state in
  let list_label = S.Editor_state.phrase state "Completions" in
  match presentation.rendered with
  | Some previous
    when previous.dialog == dialog && previous.config == config
         && previous.tooltip_class = tooltip_class && previous.list_label = list_label
         && Option.equal ( == ) previous.info info -> previous.overlay
  | _ ->
      let overlay = compose view dialog config rows selected info tooltip_class list_label in
      presentation.rendered <- Some { dialog; config; tooltip_class; list_label; info; overlay };
      overlay

let overlays view =
  match Editor.plugin view plugin with
  | None -> []
  | Some presentation ->
      (match State.dialog (Editor.state view) with
      | Some dialog -> [render view presentation dialog]
      | None ->
          presentation.rows <- None;
          presentation.rendered <- None;
          reset view presentation;
          [])

let extension ~apply_option = S.Extension.group
    [Editor.Plugin.of_ plugin apply_option; S.Facet.of_ Editor.overlays overlays; Theme.extension]
