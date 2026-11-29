module Test = Tooltip_cases
module State = Test.State
module E = Test.E
module T = Test.View.Tooltip
module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Geometry = Browser.Geometry

type mouse_event
type mouse_options

external options :
  bubbles:bool -> clientX:float -> clientY:float -> mouse_options = ""
[@@mel.obj]

external mouse_event : string -> mouse_options -> mouse_event = "MouseEvent"
[@@mel.new]

external dispatch : Dom.node -> mouse_event -> bool = "dispatchEvent"
[@@mel.send]

external text : Dom.element -> string = "textContent" [@@mel.get]
external class_name : Dom.element -> string = "className" [@@mel.get]

type style

external style : Dom.element -> style = "style" [@@mel.get]
external position : style -> string = "position" [@@mel.get]

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external color : style -> string = "color" [@@mel.get]

external query : Dom.element -> string -> Dom.element option = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]

external later : (unit -> unit) -> int -> int = "setTimeout"

let node = Dom.node_of_element

let has_class element name =
  List.mem name (String.split_on_char ' ' (class_name element))

let setup on_error extensions : Test.fixture =
  let document = Option.get (Dom.global_document ()) in
  let root = Dom.Document document in
  let workspace = Option.get (Dom.query_selector root "#workspace") in
  let editor = Dom.create_element document "div" in
  let scroller = Dom.create_element document "div" in
  let content = Dom.create_element document "div" in
  Dom.append_child (node workspace) (node editor);
  Dom.append_child (node editor) (node scroller);
  Dom.append_child (node scroller) (node content);
  let host =
    Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content ()
  in
  let doc = State.Utf16.of_utf8_result "test" |> Result.get_ok in
  let view =
    E.create ~host:host.host ~doc:(State.Change_set.String doc) ~extensions ()
  in
  host.attach view;
  let move pos =
    let line = Option.get (query content ".cm-line") in
    let rect = Option.get (E.coords_at_pos view pos) in
    let options =
      options ~bubbles:true ~clientX:(rect.left +. 1.) ~clientY:(rect.top +. 1.)
    in
    ignore (dispatch (node line) (mouse_event "mousemove" options))
  in
  let sections () =
    Option.bind (query editor ".cm-tooltip") (fun tooltip ->
        if not (has_class tooltip "cm-tooltip-hover") then
          failwith "Missing hover class";
        let rec sections i =
          match Dom.child_at (node tooltip) i with
          | None -> []
          | Some child ->
              let section = Option.get (Dom.as_element child) in
              if not (has_class section "cm-tooltip-section") then
                failwith "Missing section class";
              text section :: sections (i + 1)
        in
        if
          not
            (has_class tooltip "cm-tooltip-above"
            || has_class tooltip "cm-tooltip-below")
        then None
        else Some (sections 0))
  in
  let destroy () =
    E.destroy view |> Result.get_ok;
    if Option.is_some (query editor ".cm-tooltip") then
      failwith "Tooltip nodes leaked on destroy";
    Dom.remove_child (node workspace) (node editor)
  in
  let later next =
    ignore
      (later
         (fun () -> try next () with exn -> on_error (Printexc.to_string exn))
         30)
  in
  { view; move; sections; later; destroy }

let positioning () =
  let document = Option.get (Dom.global_document ()) in
  let root = Dom.Document document in
  let workspace = Option.get (Dom.query_selector root "#workspace") in
  let append parent =
    let element = Dom.create_element document "div" in
    Dom.append_child (node parent) (node element);
    element
  in
  let editor = append workspace in
  let scroller = append editor in
  let content = append scroller in
  let portal = append workspace in
  Dom.set_attribute portal "style"
    "transform: scale(1.5); transform-origin: top left; width: 250px; height: \
     80px";
  let host =
    Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content ()
  in
  let mounted = ref 0 and destroyed = ref 0 in
  let first = Dom.create_element document "div" in
  let second = Dom.create_element document "div" in
  let tip ?(arrow = false) element =
    Dom.set_attribute element "style" "width: 40px; min-height: 20px";
    let create _ =
      T.contents
        (Browser.Editor_host.tooltip_content element)
        ~mount:(fun _ -> incr mounted)
        ~destroy:(fun () -> incr destroyed)
    in
    State.Facet.of_ E.show_tooltip (Some (T.make ~pos:0 ~arrow create))
  in
  let placement = State.Compartment.create ()
  and theme = State.Compartment.create () in
  let tooltip_color rgb =
    [ (".cm-tooltip", Some [ ("color", Style_mod.Value rgb) ]) ]
  in
  let config parent =
    E.tooltips
      (T.config ?parent
         ~space:(fun _ -> { left = 0.; top = 0.; right = 500.; bottom = 400. })
         ())
  in
  let extensions =
    State.Extension.group
      [
        tip ~arrow:true first;
        tip second;
        E.base_theme (tooltip_color "rgb(11, 22, 33)") |> Result.get_ok;
        State.Compartment.of_ theme State.Extension.empty;
        State.Compartment.of_ placement
          (config (Some (Browser.Editor_host.tooltip_parent portal)));
      ]
  in
  let doc = State.Utf16.of_utf8_result "test" |> Result.get_ok in
  let view =
    E.create ~host:host.host ~doc:(State.Change_set.String doc) ~extensions ()
  in
  host.attach view;
  let anchor = Option.get (E.coords_at_pos view 0) in
  let first_box = Geometry.element_box first
  and second_box = Geometry.element_box second in
  if position (style first) <> "absolute" then
    failwith "Transformed portal did not fall back to absolute";
  if abs_float (Geometry.top first_box -. anchor.bottom -. 7.) > 1. then
    failwith
      "Tooltip top was not converted from client to scaled portal coordinates";
  if Geometry.top second_box < Geometry.bottom first_box +. 1. then
    failwith
      (Printf.sprintf
         "Collision left second tooltip at %.2f versus first bottom %.2f"
         (Geometry.top second_box)
         (Geometry.bottom first_box));
  if not (Dom.contains (node portal) (node first)) then
    failwith "Tooltip was not mounted in the portal";
  let color () =
    color (computed_style (Option.get (Dom.window document)) first)
  in
  if color () <> "rgb(11, 22, 33)" then
    failwith "Portal tooltip did not receive the base theme";
  let themed =
    E.theme ~dark:true (tooltip_color "rgb(44, 55, 66)") |> Result.get_ok
  in
  E.dispatch_specs view
    [
      State.Transaction.spec
        ~effects:[ State.Compartment.reconfigure theme themed ]
        ();
    ]
  |> Result.get_ok;
  if color () <> "rgb(44, 55, 66)" then
    failwith "Portal tooltip did not update its theme";
  let reconfigure = State.Compartment.reconfigure placement (config None) in
  E.dispatch_specs view [ State.Transaction.spec ~effects:[ reconfigure ] () ]
  |> Result.get_ok;
  if
    (not (Dom.contains (node editor) (node first)))
    || Dom.child_count (node portal) <> 0
    || !mounted <> 2 || !destroyed <> 0
  then failwith "Portal change did not retain tooltip nodes";
  E.destroy view |> Result.get_ok;
  if !destroyed <> 2 || Dom.contains (node editor) (node first) then
    failwith "Explicit tooltip teardown did not release its views";
  Dom.remove_child (node workspace) (node portal);
  Dom.remove_child (node workspace) (node editor)

let run passed finished on_error =
  Test.run (setup on_error) passed (fun () ->
      positioning ();
      passed
        "Scaled portal positioning, collision, theme, retention and teardown";
      finished ())
