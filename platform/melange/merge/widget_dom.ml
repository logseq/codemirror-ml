module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Input = Browser.Input
module Shared = Codemirror_merge.Merge_widget
module View = Codemirror_ml_view

let render ~document ~position ~changed description =
  let root = ref None in
  let action callback event =
    match Option.bind !root position with
    | Some (view, pos) when callback view ~pos -> Input.prevent_default event
    | _ -> ()
  in
  let rec build = function
    | Shared.Text text ->
        ( Dom.node_of_text (Dom.create_text document (Browser_dom.utf16 text)),
          Fun.id )
    | Shared.Element { tag; attributes; children; on_mouse_down; on_click } ->
        let element = Browser_dom.element document tag in
        List.iter
          (fun (name, value) -> Browser_dom.set_attr element name value)
          attributes;
        let node = Browser_dom.node element in
        let release_children = children_at node children in
        let target = Dom.target_of_node node in
        let mouse_down =
          Option.map
            (fun callback ->
              Input.listen target Input.mousedown (action callback))
            on_mouse_down
        in
        let click =
          Option.map
            (fun callback ->
              Input.listen target (Input.plain "click") (action callback))
            on_click
        in
        ( node,
          fun () ->
            Option.iter Input.remove mouse_down;
            Option.iter Input.remove click;
            release_children () )
    | Shared.Reveal { placeholder; content } ->
        let placeholder, release_placeholder = build placeholder in
        let release = ref release_placeholder in
        let reveal = ref None in
        reveal :=
          Some
            (Input.listen (Dom.target_of_node placeholder) (Input.plain "click")
               (fun event ->
                 Option.iter
                   (fun parent ->
                     let old = !release in
                     release :=
                       children_at ~before:placeholder parent (content ());
                     Option.iter Input.remove !reveal;
                     old ();
                     Dom.remove_child parent placeholder;
                     Input.prevent_default event;
                     changed ())
                   (Dom.parent placeholder)));
        ( placeholder,
          fun () ->
            Option.iter Input.remove !reveal;
            !release () )
  and children_at ?before parent children =
    let releases =
      List.map
        (fun child ->
          let node, release = build child in
          Dom.insert_before parent node ~before;
          release)
        children
    in
    fun () -> List.iter (fun release -> release ()) releases
  in
  let description =
    match description with
    | Shared.Element _ -> description
    | Shared.Text _ | Shared.Reveal _ -> Shared.element "span" [ description ]
  in
  let node, release = build description in
  root := Some node;
  (Option.get (Dom.as_element node), release)

type ('key, 'value) weak_map

external weak_map : unit -> ('key, 'value) weak_map = "WeakMap" [@@mel.new]

external weak_get : ('key, 'value) weak_map -> 'key -> 'value option = "get"
[@@mel.send] [@@mel.return undefined_to_opt]

external weak_set : ('key, 'value) weak_map -> 'key -> 'value -> unit = "set"
[@@mel.send]

external weak_delete : ('key, 'value) weak_map -> 'key -> bool = "delete"
[@@mel.send]

let class_of = function
  | Shared.Element { attributes; _ } -> List.assoc_opt "class" attributes
  | _ -> None

let is_spacer description = class_of description = Some "cm-mergeSpacer"

let editor_host ~document ~position ~changed =
  let mounted = weak_map () in
  let mount widget =
    Option.map
      (fun (description, _) ->
        let element, release =
          render ~document ~position ~changed description
        in
        let target = Browser_dom.target element in
        let listeners =
          if is_spacer description then (
            Browser_dom.spacer_height element
              (View.Decoration.Widget.estimated_height widget);
            [])
          else
            let mouse =
              Input.listen target Input.mousedown Input.stop_propagation
            in
            let click =
              Input.listen target (Input.plain "click") Input.stop_propagation
            in
            if class_of description = Some "cm-collapsedLines" then
              [ mouse; click ]
            else
              [
                mouse;
                click;
                Input.listen target Input.keydown Input.stop_propagation;
                Input.listen target Input.touchstart Input.stop_propagation;
              ]
        in
        let release () =
          List.iter Input.remove listeners;
          release ()
        in
        weak_set mounted element release;
        element)
      (Shared.describe widget)
  and update element ~previous widget =
    match (Shared.describe previous, Shared.describe widget) with
    | Some (before, _), Some (after, _) when is_spacer before && is_spacer after
      ->
        Browser_dom.spacer_height element
          (View.Decoration.Widget.estimated_height widget);
        true
    | _ -> false
  and destroy element _ =
    Option.iter (fun release -> release ()) (weak_get mounted element);
    ignore (weak_delete mounted element)
  in
  {
    Browser.Editor_render.mount;
    update;
    destroy;
    editable = (fun _ -> false);
    coords = (fun _ _ ~offset:_ ~side:_ -> None);
  }
