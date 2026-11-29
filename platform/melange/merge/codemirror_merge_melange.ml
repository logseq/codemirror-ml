(* Browser realization of @codemirror/merge 6.13.0, src/deco.ts,
   src/mergeview.ts and src/unified.ts, at
   d206cc871bf9f8bdaaa46e1030265da8bce468b5 (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Merge = Codemirror_merge
module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Input = Browser.Input
module Editor_render = Browser.Editor_render
module Editor_host = Browser.Editor_host
module E = View.Editor_view
module Gutter = View.Gutter

type render_action =
  Merge.Unified.action -> ([ `Mouse ] Input.event -> unit) -> Dom.element

external offset_top : Dom.element -> float = "offsetTop" [@@mel.get]

let node = Dom.node_of_element
let append parent child = Dom.append_child (node parent) (node child)
let insert parent child before =
  Dom.insert_before (node parent) (node child) ~before:(Option.map node before)

let detach elt =
  let elt = node elt in
  Option.iter (fun parent -> Dom.remove_child parent elt) (Dom.parent elt)

let element_in doc ?(cls = "") tag =
  let elt = Dom.create_element doc tag in
  if cls <> "" then Dom.set_attribute elt "class" cls;
  elt

let pixels value = Printf.sprintf "%.12gpx" value
let style element value = Dom.set_attribute element "style" value

let append_utf16 doc parent text =
  let text = State.Utf16.to_code_units text in
  let text = Result.get_ok (Browser.Utf16.of_code_units text) in
  Dom.append_child (node parent) (Dom.node_of_text (Dom.create_text doc text))

let append_label doc parent text = append_utf16 doc parent (State.Utf16.of_utf8 text)
let phrase view ?insert text = State.Editor_state.phrase (E.state view) ?insert text
let target elt = Dom.target_of_node (node elt)

let rec mount_control doc ~parent = function
  | Merge.Unified.Text text -> append_utf16 doc parent text
  | Element { tag; attributes; children; on_press } ->
      let elt = element_in doc tag in
      List.iter (fun (key, value) -> Dom.set_attribute elt key value) attributes;
      List.iter (mount_control doc ~parent:elt) children;
      Option.iter
        (fun press ->
          ignore
            (Input.listen (target elt) Input.mousedown (fun event ->
                 Input.prevent_default event;
                 press ())))
        on_press;
      append parent elt

let add_action doc ?render_action view ~position parent action =
  let name, label, apply =
    match action with
    | Merge.Unified.Accept -> ("accept", "Accept", Merge.Unified.accept_chunk)
    | Reject -> ("reject", "Reject", Merge.Unified.reject_chunk)
  in
  let press () =
    Option.iter (fun pos -> ignore (apply ~pos view)) (position ())
  in
  let run event =
    Input.prevent_default event;
    press ()
  in
  match (render_action, Merge.Unified.control_renderer (E.state view)) with
    | Some render, _ -> append parent (render action run)
    | None, Some render -> mount_control doc ~parent (render action press)
    | None, None ->
        let button = element_in doc "button" in
        Dom.set_attribute button "name" name;
        Dom.set_attribute button "type" "button";
        append_label doc button (phrase view label);
        ignore (Input.listen (target button) Input.mousedown run);
        append parent button

let append_deleted_lines doc parent lines =
  List.iter
    (fun segments ->
      let row = element_in doc ~cls:"cm-deletedLine" "div" in
      let del = element_in doc "del" in
      append parent row;
      append row del;
      if segments = [] then append del (element_in doc "br");
      List.iter
        (fun (segment : Merge.Unified.segment) ->
          if segment.classes = "" then append_utf16 doc del segment.text
          else (
            let span = element_in doc ~cls:segment.classes "span" in
            append_utf16 doc span segment.text;
            append del span))
        segments)
    lines

let render_deletion doc ?render_action view ~position root widget =
  match Merge.Unified.deletion ~view widget with
  | None -> ()
  | Some deletion ->
      if deletion.controls then (
        let controls = element_in doc ~cls:"cm-chunkButtons" "div" in
        append root controls;
        add_action doc ?render_action view ~position controls Merge.Unified.Accept;
        add_action doc ?render_action view ~position controls Merge.Unified.Reject);
      append_deleted_lines doc root deletion.lines_before;
      Option.iter
        (fun (count, expand_lines) ->
          let expand = element_in doc ~cls:"cm-collapsedLines" "div" in
          Dom.set_attribute expand "role" "button";
          append_label doc expand
            (phrase view "$ more lines" ~insert:[ string_of_int count ]);
          append root expand;
          ignore
            (Input.listen (target expand) (Input.plain "click") (fun _ ->
                 match Dom.parent (node expand) with
                 | Some parent when Dom.same_node parent (node root) ->
                     let extra = element_in doc "div" in
                     append_deleted_lines doc extra (expand_lines ());
                     insert root extra (Some expand);
                     detach expand;
                     E.request_measure view
                 | _ -> ())))
        deletion.hidden;
      append_deleted_lines doc root deletion.lines_after

let deleted_marker = Gutter.marker ~element_class:"cm-deletedLineGutter" ()

let change_gutter doc ~scroller ~content =
  let gutter = element_in doc ~cls:"cm-gutter cm-changeGutter" "div" in
  let mounted = ref false in
  let signature = ref [] in
  Dom.set_attribute gutter "aria-hidden" "true";
  style gutter "align-self: stretch; flex-shrink: 0; position: sticky; inset-inline-start: 0";
  let render view =
    match State.Editor_state.facet (E.state view) Merge.Merge.config with
    | Some config when config.mark_gutter ->
        if not !mounted then (
          insert scroller gutter (Some content);
          mounted := true);
        let padding_top, scale_y =
          match E.layout_sample view with
          | Some sample -> (sample.padding_top *. sample.scale.y, sample.scale.y)
          | None -> (0., 1.)
        in
        let rows =
          Gutter.rows
            {
              markers = [ Merge.Deco.gutter_markers view ];
              line_marker = (fun _ _ -> None);
              widget_marker =
                (fun widget _ ->
                  if Merge.Unified.is_deletion widget then Some deleted_marker else None);
              render_empty_elements = false;
            }
            ~viewport_from:(E.viewport view).from ~padding_top
            ~scale_y:(max Float.epsilon scale_y) ~line_classes:[] ~widget_classes:[]
            (E.viewport_line_blocks view)
          |> List.map (fun (row : unit Gutter.row) ->
              (Gutter.row_class row.markers, row.height, row.above))
        in
        if !signature <> rows then (
          let rec write current = function
            | [] ->
                let rec remove = function
                  | None -> ()
                  | Some child ->
                      let following = Dom.next_sibling child in
                      Dom.remove_child (node gutter) child;
                      remove following
                in
                remove current
            | (cls, height, above) :: rest ->
                let row, following =
                  match Option.bind current Dom.as_element with
                  | Some row -> (row, Dom.next_sibling (node row))
                  | None ->
                      let row = element_in doc "div" in
                      append gutter row;
                      (row, None)
                in
                Dom.set_attribute row "class" cls;
                style row ("height: " ^ pixels height ^ "; margin-top: " ^ pixels above);
                write following rest
          in
          write (Dom.first_child (node gutter)) rows;
          signature := rows)
    | _ when !mounted ->
        detach gutter;
        mounted := false
    | _ -> ()
  in
  (render, fun () -> detach gutter)

let bind_pane ~root ~editor ~scroller ~content ?vertical_scroller ?widgets
    ?render_action ?nonce () =
  let doc = Dom.document_of_root root in
  let editor_view = ref None and retained_host = ref None in
  let pending = ref [] in
  let on_attach run =
    match !editor_view with
    | Some view -> run view
    | None -> pending := run :: !pending
  in
  let position elt () =
    Option.bind !retained_host (fun (retained : Editor_host.retained) ->
        retained.pos_from_dom { Dom.node = node elt; offset = 0 })
  in
  let is_merge widget =
    Option.is_some (Merge.Deco.spacer_height widget)
    || Option.is_some (Merge.Deco.collapsed_lines widget)
    || Merge.Unified.is_deletion widget
    || Option.is_some (Merge.Unified.inline_deletion widget)
  in
  let mount widget =
    match Merge.Deco.spacer_height widget with
    | Some height ->
        let elt = element_in doc ~cls:"cm-mergeSpacer" "div" in
        style elt ("height: " ^ pixels height);
        Some elt
    | None -> (
        match Merge.Deco.collapsed_lines widget with
        | Some count ->
            let elt = element_in doc ~cls:"cm-collapsedLines" "div" in
            Dom.set_attribute elt "role" "button";
            on_attach (fun view ->
                append_label doc elt
                  (phrase view "$ unchanged lines" ~insert:[ string_of_int count ]);
                ignore
                  (Input.listen (target elt) (Input.plain "click") (fun _ ->
                       Option.iter (Merge.Deco.expand_unchanged view) (position elt ()))));
            Some elt
        | None when Merge.Unified.is_deletion widget ->
            let elt = element_in doc ~cls:"cm-deletedChunk" "div" in
            on_attach (fun view ->
                render_deletion doc ?render_action view ~position:(position elt) elt widget);
            Some elt
        | None -> (
            match Merge.Unified.inline_deletion widget with
            | Some text ->
                let elt = element_in doc ~cls:"cm-deletedText" "del" in
                append_utf16 doc elt text;
                Some elt
            | None -> Option.bind widgets (fun host -> host.Editor_render.mount widget)))
  in
  let update elt ~previous widget =
    match (Merge.Deco.spacer_height previous, Merge.Deco.spacer_height widget) with
    | Some _, Some height ->
        style elt ("height: " ^ pixels height);
        true
    | _ when is_merge previous || is_merge widget -> false
    | _ ->
        Option.fold ~none:false
          ~some:(fun host -> host.Editor_render.update elt ~previous widget) widgets
  in
  let merged_widgets : Editor_render.widget_host =
    {
      mount;
      update;
      destroy =
        (fun elt widget ->
          if not (is_merge widget) then
            Option.iter (fun host -> host.Editor_render.destroy elt widget) widgets);
      editable =
        (fun widget ->
          (not (is_merge widget))
          && Option.fold ~none:false
               ~some:(fun host -> host.Editor_render.editable widget) widgets);
      coords =
        (fun elt widget ~offset ~side ->
          if is_merge widget then None
          else Option.bind widgets (fun host -> host.Editor_render.coords elt widget ~offset ~side));
    }
  in
  let render_gutter, destroy_gutter = change_gutter doc ~scroller ~content in
  let retained =
    Editor_host.bind_retained ~root ~editor ~scroller ~content ?vertical_scroller
      ~widgets:merged_widgets ?nonce ()
  in
  retained_host := Some retained;
  let host =
    {
      retained.host with
      render =
        (fun request ->
          let redrawn = retained.host.render request in
          Option.iter render_gutter !editor_view;
          redrawn);
      destroy =
        (fun () ->
          retained.host.destroy ();
          destroy_gutter ();
          editor_view := None;
          retained_host := None;
          pending := []);
    }
  in
  let attach view =
    retained.attach view;
    editor_view := Some view;
    List.iter (fun run -> run view) (List.rev !pending);
    pending := [];
    render_gutter view;
    E.request_measure view
  in
  { retained with host; attach }

let bind_unified ~root ~editor ~scroller ~content ?widgets ?render_action ?nonce () =
  bind_pane ~root ~editor ~scroller ~content ?widgets ?render_action ?nonce ()

module Split = Merge.Mergeview

type split = {
  controller : Split.t;
  element : Dom.element;
  set_renderer : (unit -> Dom.element) option -> unit;
  release : unit -> unit;
}

let controller split = split.controller
let element split = split.element
let set_revert_renderer split render = split.set_renderer render

let create_split ~root ?parent ?orientation ?revert ?highlight_changes ?gutter
    ?collapse ?diff_config ?render_revert_control ?widgets_a ?widgets_b ?nonce
    ~a ~b () =
  let doc = Dom.document_of_root root in
  let outer = element_in doc ~cls:"cm-mergeView" "div" in
  let editors = element_in doc ~cls:"cm-mergeViewEditors" "div" in
  let controls = element_in doc ~cls:"cm-merge-revert" "div" in
  append outer editors;
  let pane widgets =
    let wrapper = element_in doc ~cls:"cm-mergeViewEditor" "div" in
    let editor = element_in doc "div" in
    let scroller = element_in doc "div" in
    let content = element_in doc "div" in
    append wrapper editor;
    append editor scroller;
    append scroller content;
    let retained =
      bind_pane ~root ~editor ~scroller ~content ~vertical_scroller:outer
        ?widgets ?nonce ()
    in
    (wrapper, scroller, retained)
  in
  let wrap_a, scroller_a, retained_a = pane widgets_a in
  let wrap_b, scroller_b, retained_b = pane widgets_b in
  let orientation = Option.value orientation ~default:Split.A_b in
  let order = ref None and buttons = ref [] in
  let render_control = ref render_revert_control in
  let controller = ref None in
  let clear_controls () =
    List.iter (fun (_, elt, _) -> detach elt) !buttons;
    buttons := []
  in
  let sync (layout : Split.layout) =
    if !order <> Some (layout.orientation, layout.revert) then (
      clear_controls ();
      let first, second =
        match layout.orientation with A_b -> (wrap_a, wrap_b) | B_a -> (wrap_b, wrap_a)
      in
      append editors first;
      if Option.is_some layout.revert then append editors controls
      else detach controls;
      append editors second;
      order := Some (layout.orientation, layout.revert));
    match (layout.revert, !controller) with
    | Some direction, Some controller ->
        let left =
          match (layout.orientation, direction) with
          | A_b, B_to_a | B_a, A_to_b -> true
          | _ -> false
        in
        let mount chunk =
          let elt =
            match !render_control with
            | Some render -> render ()
            | None ->
                let btn = element_in doc "button" in
                let label = phrase (Split.a controller) "Revert this chunk" in
                Dom.set_attribute btn "aria-label" label;
                Dom.set_attribute btn "title" label;
                Dom.set_attribute btn "type" "button";
                append_label doc btn (if left then "⇜" else "⇝");
                btn
          in
          Dom.set_attribute elt "data-chunk" (string_of_int chunk);
          ignore
            (Input.listen (target elt) Input.mousedown (fun event ->
                 if Split.revert_chunk controller chunk then Input.prevent_default event));
          elt
        in
        let rec update rev current (wanted : Split.revert_button list) =
          match (current, wanted) with
          | (index, elt, top) :: rest, button :: wanted when index = button.chunk ->
              if top <> button.top then style elt ("top: " ^ pixels button.top);
              update ((index, elt, button.top) :: rev) rest wanted
          | (index, elt, _) :: rest, button :: _ when index < button.chunk ->
              detach elt;
              update rev rest wanted
          | _, button :: rest ->
              let elt = mount button.chunk in
              style elt ("top: " ^ pixels button.top);
              let before =
                match current with (_, elt, _) :: _ -> Some elt | [] -> None
              in
              insert controls elt before;
              update ((button.chunk, elt, button.top) :: rev) current rest
          | _, [] ->
              List.iter (fun (_, elt, _) -> detach elt) current;
              List.rev rev
        in
        buttons := update [] !buttons layout.buttons
    | _ -> ()
  in
  sync { orientation; revert; buttons = [] };
  Option.iter (fun parent -> Dom.append_child parent (node outer)) parent;
  let split =
    Split.create ~orientation ?revert ?highlight_changes ?gutter ?collapse
      ?diff_config ~host_a:retained_a.host ~host_b:retained_b.host
      ~scroll_offset_top:(function A -> offset_top scroller_a | B -> offset_top scroller_b)
      ~request_frame:retained_a.host.request_frame ~on_layout:sync ~a ~b ()
  in
  controller := Some split;
  retained_a.attach (Split.a split);
  retained_b.attach (Split.b split);
  sync (Split.layout split);
  let set_renderer render =
    render_control := render;
    clear_controls ();
    sync (Split.layout split)
  in
  let release () =
    Split.destroy split;
    controller := None;
    clear_controls ();
    detach outer
  in
  { controller = split; element = outer; set_renderer; release }

let destroy split = split.release ()
