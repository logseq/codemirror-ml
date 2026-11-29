(* Browser operations for upstream view/src/tooltip.ts, 6.44.2 (MIT). *)
module Core = Codemirror_ml_view.View_host
module Tip = Core.Tooltip_surface
module Scroll = Codemirror_ml_view.Scroll_layout

type style
type tokens
type navigator
type resize_observer
type intersection_observer
type intersection_entry
type global

external global : global = "globalThis"
external browser_navigator : Dom.window -> navigator = "navigator" [@@mel.get]
external user_agent : navigator -> string = "userAgent" [@@mel.get]
external touch_points : navigator -> int = "maxTouchPoints" [@@mel.get]

external document_element : Dom.document -> Dom.element = "documentElement"
[@@mel.get]

external client_width : Dom.element -> float = "clientWidth" [@@mel.get]
external client_height : Dom.element -> float = "clientHeight" [@@mel.get]
external offset_width : Dom.element -> float = "offsetWidth" [@@mel.get]
external offset_height : Dom.element -> float = "offsetHeight" [@@mel.get]

external offset_parent : Dom.element -> Dom.element option = "offsetParent"
[@@mel.get] [@@mel.return null_to_opt]

external connected : Dom.node -> bool = "isConnected" [@@mel.get]
external style : Dom.element -> style = "style" [@@mel.get]

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external property : style -> string -> string = "getPropertyValue" [@@mel.send]
external set : style -> string -> string -> unit = "setProperty" [@@mel.send]
external scroll_x : Dom.window -> float = "scrollX" [@@mel.get]
external tokens : Dom.element -> tokens = "classList" [@@mel.get]
external add_class : tokens -> string -> unit = "add" [@@mel.send]
external toggle_class : tokens -> string -> bool -> bool = "toggle" [@@mel.send]

external query : Dom.element -> string -> Dom.element option = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]

external has_property : global -> string -> bool = "has" [@@mel.scope "Reflect"]

external make_resize : (unit -> unit) -> resize_observer = "ResizeObserver"
[@@mel.new]

external observe_resize : resize_observer -> Dom.element -> unit = "observe"
[@@mel.send]

external stop_resize : resize_observer -> unit = "disconnect" [@@mel.send]

type intersection_config

external threshold : threshold:float array -> intersection_config = ""
[@@mel.obj]

external make_intersection :
  (intersection_entry array -> unit) ->
  intersection_config ->
  intersection_observer = "IntersectionObserver"
[@@mel.new]

external intersection_ratio : intersection_entry -> float = "intersectionRatio"
[@@mel.get]

external observe_intersection : intersection_observer -> Dom.element -> unit
  = "observe"
[@@mel.send]

external stop_intersection : intersection_observer -> unit = "disconnect"
[@@mel.send]

let node = Dom.node_of_element
let element_key : Dom.element Tip.key = Tip.key ()
let content element = Tip.Custom (Tip.pack element_key element)
let parent element = Tip.pack element_key element

type item = {
  element : Dom.element;
  portal : Dom.element option;
  mutable owned_arrow : Dom.element option;
}

let rect elt : Core.rect =
  let box = Geometry.element_box elt in
  {
    left = Geometry.left box;
    top = Geometry.top box;
    right = Geometry.right box;
    bottom = Geometry.bottom box;
  }

let detach elt =
  let node = node elt in
  Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node)

let px n = Printf.sprintf "%.6gpx" n
let outside = "-10000px"

let parse_px text =
  if String.ends_with ~suffix:"px" text then
    Option.value
      (float_of_string_opt (String.sub text 0 (String.length text - 2)))
      ~default:0.
  else 0.

let contains_string text needle =
  let rec loop at =
    at + String.length needle <= String.length text
    && (String.sub text at (String.length needle) = needle || loop (at + 1))
  in
  loop 0

let fixed_space window doc =
  let root = document_element doc in
  let width = client_width root in
  let height = client_height root in
  let style = computed_style window root in
  let left, right =
    if contains_string (property style "scrollbar-gutter") "stable" then
      let box = rect root and x = scroll_x window in
      ( max 0. (box.left +. x -. parse_px (property style "margin-left")),
        min width (box.right +. x +. parse_px (property style "margin-right"))
      )
    else (0., width)
  in
  ({ Core.left; right; top = 0.; bottom = height } : Core.rect)

let make ~root ~editor ~scroller ~covered ~theme_classes =
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let item_key = Tip.key () and target_key = Tip.key () in
  let element () = Dom.create_element document "div" in
  let wrap ?portal element =
    Tip.pack item_key { element; portal; owned_arrow = None }
  in
  let target node = Tip.pack target_key node in
  let unpack raw =
    match Tip.unpack item_key raw with
    | Some item -> item
    | None -> invalid_arg "Tooltip node belongs to another browser host"
  in
  let active_portal = ref None in
  let previous_classes = ref "" in
  let sync_theme () =
    Option.iter
      (fun div ->
        let classes = "cm-tooltip-portal " ^ theme_classes () in
        if classes <> !previous_classes then (
          Dom.set_attribute div "class" (Utf16.decode_utf8 classes);
          previous_classes := classes))
      !active_portal
  in
  let container parent =
    match Option.bind parent (Tip.unpack element_key) with
    | None -> wrap editor
    | Some portal ->
        let div = element () in
        active_portal := Some div;
        previous_classes := "";
        sync_theme ();
        set (style div) "position" "relative";
        Dom.append_child (node portal) (node div);
        wrap ~portal div
  in
  let create role contents =
    let div =
      match contents with
      | Tip.Empty -> element ()
      | Text text ->
          let div = element () in
          let text =
            text |> Codemirror_ml_state.Utf16.to_code_units
            |> Utf16.of_code_units |> Result.get_ok
          in
          Dom.append_child (node div)
            (Dom.node_of_text (Dom.create_text document text));
          div
      | Custom payload -> (
          match Tip.unpack element_key payload with
          | None -> element ()
          | Some div -> div)
    in
    let classes =
      match role with
      | Tip.Tooltip -> [ "cm-tooltip" ]
      | Hover -> [ "cm-tooltip"; "cm-tooltip-hover" ]
      | Section -> [ "cm-tooltip-section" ]
      | Arrow -> [ "cm-tooltip-arrow" ]
    in
    List.iter (add_class (tokens div)) classes;
    wrap div
  in
  let find_arrow item = query item.element ":scope > .cm-tooltip-arrow" in
  let arrow item enabled =
    let item = unpack item in
    match (enabled, item.owned_arrow) with
    | false, Some arrow ->
        detach arrow;
        item.owned_arrow <- None
    | true, None when Option.is_none (find_arrow item) ->
        let arrow = element () in
        add_class (tokens arrow) "cm-tooltip-arrow";
        Dom.append_child (node item.element) (node arrow);
        item.owned_arrow <- Some arrow
    | _ -> ()
  in
  let sync ~parent children =
    let parent = unpack parent in
    let first = Option.map node (find_arrow parent) in
    let container = node parent.element in
    let equal = Option.equal Dom.same_node in
    ignore
      (List.fold_right
         (fun child before ->
           let child = node (unpack child).element in
           if
             not
               (equal (Dom.parent child) (Some container)
               && equal (Dom.next_sibling child) before)
           then Dom.insert_before container child ~before;
           Some child)
         children first)
  in
  let position item position =
    let element = (unpack item).element in
    set (style element) "position"
      (match position with Tip.Fixed -> "fixed" | Absolute -> "absolute")
  in
  let ios, safari =
    match window with
    | None -> (false, false)
    | Some window ->
        let navigator = browser_navigator window in
        let agent = user_agent navigator in
        let has = contains_string agent in
        ( has "iPhone" || has "iPad" || has "iPod"
          || (has "Macintosh" && touch_points navigator > 1),
          has "AppleWebKit" && not (has "Chrome" || has "Chromium" || has "Edg")
        )
  in
  let fixed_supported element =
    if ios then false
    else if safari then
      if
        property (style element) "top" = outside
        && property (style element) "left" = "0px"
      then
        let box = rect element in
        abs_float (box.top +. 10000.) <= 1. && abs_float box.left <= 1.
      else true
    else
      match offset_parent element with
      | None -> true
      | Some parent ->
          Option.exists
            (fun body -> Dom.same_node (node body) (node parent))
            (Dom.body document)
  in
  let geometry ~parent ~position ~first =
    let parent = unpack parent in
    Option.map
      (fun window ->
        let parent_box = rect parent.element in
        let fixed_supported =
          position <> Tip.Fixed || fixed_supported (unpack first).element
        in
        let space = fixed_space window document in
        let scale : Core.point =
          if position = Tip.Fixed && fixed_supported then { x = 1.; y = 1. }
          else
            let reference =
              Option.value parent.portal ~default:parent.element
            in
            let measured =
              if Option.is_none parent.portal then parent_box
              else rect reference
            in
            let ratio client offset =
              if client > 0. && offset > 0. then client /. offset else 1.
            in
            {
              x =
                ratio (measured.right -. measured.left) (offset_width reference);
              y =
                ratio
                  (measured.bottom -. measured.top)
                  (offset_height reference);
            }
        in
        let visible =
          List.fold_left
            (fun (box : Core.rect) (margin : _ Scroll.covered) ->
              let edge combine a = function
                | None -> a
                | Some b -> combine a b
              in
              {
                Core.left = edge max box.left margin.left;
                right = edge min box.right margin.right;
                top = edge max box.top margin.top;
                bottom = edge min box.bottom margin.bottom;
              })
            (rect scroller) (covered ())
        in
        {
          Tip.visible;
          space;
          parent = parent_box;
          scale;
          fixed_left = space.left;
          fixed_supported;
        })
      window
  in
  let place item placement =
    let item = unpack item in
    let css = style item.element in
    match placement with
    | None ->
        set css "top" outside;
        if property css "left" = "" then set css "left" "0px"
    | Some (p : Tip.placement) ->
        set css "top" (px p.top);
        let old_left = property css "left" in
        if old_left = "" || abs_float (p.left -. parse_px old_left) > 1. then
          set css "left" (px p.left);
        set css "height" (Option.fold ~none:"" ~some:px p.height);
        let tokens = tokens item.element in
        ignore (toggle_class tokens "cm-tooltip-above" p.above);
        ignore (toggle_class tokens "cm-tooltip-below" (not p.above));
        Option.iter
          (fun arrow -> set (style arrow) "left" (px p.arrow_left))
          (find_arrow item)
  in
  let scroll_watchers = ref [] in
  let scroll_subscriptions = ref [] in
  let start_scroll () =
    let on_scroll event =
      let target = Option.bind (Input.target event) Dom.node_of_target in
      let affects_layout =
        match target with
        | None -> true
        | Some target ->
            (not (Dom.same_node target (node scroller)))
            && (Dom.contains target (node editor)
               || List.exists
                    (fun (element, _) -> Dom.contains target (node element))
                    !scroll_watchers)
      in
      if affects_layout then
        match !scroll_watchers with (_, refresh) :: _ -> refresh () | [] -> ()
    in
    let targets =
      Option.to_list (Option.map Dom.target_of_window window)
      @
      match root with
      | Dom.Document _ -> []
      | Shadow_root shadow ->
          [ Dom.target_of_node (Dom.node_of_shadow_root shadow) ]
    in
    scroll_subscriptions :=
      List.map
        (fun target ->
          Input.listen ~capture:true ~passive:true target Input.scroll on_scroll)
        targets
  in
  let watch item ~resize ~leave =
    let element = (unpack item).element in
    if !scroll_watchers = [] then start_scroll ();
    let entry = (element, resize) in
    scroll_watchers := entry :: !scroll_watchers;
    let target = Dom.target_of_node (node element) in
    let listener =
      Input.listen target Input.mouseleave (fun event ->
          leave
            (Option.bind (Input.related_target event) Dom.node_of_target
            |> Option.exists (Dom.contains (node editor))))
    in
    let resize_observer =
      if has_property global "ResizeObserver" then (
        let observer = make_resize resize in
        observe_resize observer element;
        Some observer)
      else None
    in
    let intersection =
      if has_property global "IntersectionObserver" then (
        let observer =
          make_intersection
            (fun entries ->
              if
                Array.length entries > 0
                && intersection_ratio entries.(Array.length entries - 1) < 1.
              then resize ())
            (threshold ~threshold:[| 1. |])
        in
        observe_intersection observer element;
        Some observer)
      else None
    in
    fun () ->
      Input.remove listener;
      Option.iter stop_resize resize_observer;
      Option.iter stop_intersection intersection;
      scroll_watchers :=
        List.filter (fun watched -> watched != entry) !scroll_watchers;
      if !scroll_watchers = [] then (
        List.iter Input.remove !scroll_subscriptions;
        scroll_subscriptions := [])
  in
  let measured elt = if connected (node elt) then Some (rect elt) else None in
  let pointer_rect item =
    let item = unpack item in
    Option.map
      (fun (box : Core.rect) ->
        match find_arrow item with
        | None -> box
        | Some arrow ->
            let arrow = rect arrow in
            {
              box with
              top = min box.top arrow.top;
              bottom = max box.bottom arrow.bottom;
            })
      (measured item.element)
  in
  ( {
      Tip.container;
      release_container =
        (fun item ->
          let item = unpack item in
          if Option.is_some item.portal then (
            if
              Option.exists
                (fun div -> Dom.same_node (node div) (node item.element))
                !active_portal
            then active_portal := None;
            detach item.element));
      create;
      remove =
        (fun item ->
          arrow item false;
          detach (unpack item).element);
      sync;
      contains =
        (fun parent child ->
          let child =
            match Tip.unpack item_key child with
            | Some item -> Some (node item.element)
            | None -> Tip.unpack target_key child
          in
          Option.exists (Dom.contains (node (unpack parent).element)) child);
      position;
      arrow;
      rect = (fun item -> measured (unpack item).element);
      pointer_rect;
      geometry;
      place;
      watch;
    },
    target,
    sync_theme )
