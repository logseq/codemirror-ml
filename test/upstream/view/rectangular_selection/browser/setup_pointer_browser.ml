module View = Codemirror_ml_view
module E = View.Editor_view
module State = Codemirror_ml_state
module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Geometry = Browser.Geometry

type event
type pointer_options
type key_options
type style

external pointer_options :
  bubbles:bool -> cancelable:bool -> clientX:float -> clientY:float ->
  altKey:bool -> buttons:int -> pointer_options = ""
[@@mel.obj]

external key_options :
  bubbles:bool -> key:string -> keyCode:int -> altKey:bool -> key_options = ""
[@@mel.obj]

external mouse : string -> pointer_options -> event = "MouseEvent" [@@mel.new]
external drag : string -> pointer_options -> event = "DragEvent" [@@mel.new]
external key : string -> key_options -> event = "KeyboardEvent" [@@mel.new]
external dispatch : Dom.node -> event -> bool = "dispatchEvent" [@@mel.send]
external style : Dom.element -> style = "style" [@@mel.get]
external cursor : style -> string = "cursor" [@@mel.get]

let check title condition = if not condition then failwith title
let node = Dom.node_of_element

let run () =
  let document = Option.get (Dom.global_document ()) in
  let create () = Dom.create_element document "div" in
  let editor = create () and scroller = create () and content = create () in
  Dom.append_child (node (Option.get (Dom.body document))) (node editor);
  Dom.append_child (node editor) (node scroller);
  Dom.append_child (node scroller) (node content);
  let extensions =
    State.Extension.group
      [ View.Setup_pointer.rectangular_selection (); View.Setup_pointer.crosshair_cursor ();
        View.Setup_pointer.drop_cursor ();
        State.Facet.of_ State.Editor_state.allow_multiple_selections true ]
  in
  let binding = Browser.Editor_host.bind_retained ~root:(Document document)
      ~editor ~scroller ~content () in
  let doc = State.Change_set.String (State.Utf16.of_utf8 "abcdef\nabcdef\nabcdef") in
  let view = E.create ~host:binding.host ~doc ~extensions () in
  binding.attach view;
  E.measure view;
  let caret pos = Option.get (E.coords_at_pos view pos) in
  let fire_on target fn name ~alt ~buttons pos =
    let loc = caret pos in
    dispatch target
      (fn name
         (pointer_options ~bubbles:true ~cancelable:true ~clientX:loc.left
            ~clientY:((loc.top +. loc.bottom) /. 2.) ~altKey:alt ~buttons))
  in
  let fire fn name = fire_on (node content) fn name in
  let press name alt =
    dispatch (node content) (key name (key_options ~bubbles:true ~key:"Alt" ~keyCode:18 ~altKey:alt))
  in
  check "no crosshair before Alt" (cursor (style content) = "");
  check "Alt keydown is passive and sets the crosshair" (press "keydown" true && cursor (style content) = "crosshair");
  check "Alt keyup clears the crosshair" (press "keyup" false && cursor (style content) = "");
  ignore (fire mouse "mousemove" ~alt:true ~buttons:0 1);
  check "mouse modifier state restores the crosshair" (cursor (style content) = "crosshair");
  check "Alt-primary starts the rectangle" (not (fire mouse "mousedown" ~alt:true ~buttons:1 1));
  ignore (fire mouse "mousemove" ~alt:false ~buttons:1 17);
  ignore (fire mouse "mouseup" ~alt:false ~buttons:0 17);
  let ranges =
    State.Editor_state.selection (E.state view)
    |> State.Editor_selection.ranges
    |> List.map (fun r -> State.Selection_range.(anchor r, head r))
  in
  check "the browser commits one range per row and reconciles the modifier"
    (ranges = [ (1, 3); (8, 10); (15, 17) ] && cursor (style content) = "");
  let marker () = Dom.query_selector (Document document) ".cm-dropCursor" in
  check "dragover stays passive" (fire drag "dragover" ~alt:false ~buttons:0 2);
  E.measure view;
  let drop_node = node (Option.get (marker ())) in
  let box = Geometry.element_box (Option.get (marker ())) and caret = caret 2 in
  check "browser positions the marker in the scroller at the caret"
    (Dom.contains (node scroller) drop_node && not (Dom.contains (node content) drop_node)
     && Float.abs ((Geometry.left box +. Geometry.right box) /. 2. -. caret.left) < 1.
     && Float.abs (Geometry.top box -. caret.top) < 1.);
  ignore (fire drag "dragleave" ~alt:false ~buttons:0 2);
  check "dragging out of content clears the marker" (marker () = None);
  ignore (fire drag "dragover" ~alt:false ~buttons:0 2);
  ignore (fire drag "dragend" ~alt:false ~buttons:0 2);
  check "dragend clears the marker before its scheduled write" (marker () = None);
  E.destroy view |> Result.get_ok;
  "Browser rectangular selection, crosshair modifier transitions and drop-cursor lifecycle"
