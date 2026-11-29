(* Based on @codemirror/view src/domobserver.ts. MIT, Marijn Haverbeke
   and contributors. *)

type constructor
type observer

external intersection_observer : Dom.window -> constructor option
  = "IntersectionObserver"
[@@mel.get] [@@mel.return undefined_to_opt]

external resize_observer : Dom.window -> constructor option = "ResizeObserver"
[@@mel.get] [@@mel.return undefined_to_opt]

let create : constructor -> (unit -> unit) -> observer =
  [%mel.raw {|(Constructor, callback) => new Constructor(callback)|}]

external observe_element : observer -> Dom.element -> unit = "observe"
[@@mel.send]

external disconnect : observer -> unit = "disconnect" [@@mel.send]

let observe ~window ~scroller ~content on_change =
  let scroller_node = Dom.node_of_element scroller in
  let owner = Dom.owner_document scroller_node in
  let body = Option.bind owner Dom.body |> Option.map Dom.node_of_element in
  let listeners = ref [] in
  let scroll = Input.plain "scroll" in
  let listen target = Input.listen target scroll (fun _ -> on_change ()) in
  let rec ancestor_nodes node =
    match Dom.composed_parent node with
    | None -> []
    | Some node when Option.exists (Dom.same_node node) body -> []
    | Some node ->
        let rest = ancestor_nodes node in
        if Option.is_some (Dom.as_element node) then node :: rest else rest
  in
  let rec reconcile nodes previous =
    match (nodes, previous) with
    | [], previous ->
        List.iter (fun (_, subscription) -> Input.remove subscription) previous;
        []
    | node :: rest, (old, subscription) :: tail when Dom.same_node node old ->
        (old, subscription) :: reconcile rest tail
    | nodes, previous ->
        List.iter (fun (_, subscription) -> Input.remove subscription) previous;
        List.map (fun node -> (node, listen (Dom.target_of_node node))) nodes
  in
  let refresh () =
    listeners := reconcile (ancestor_nodes scroller_node) !listeners
  in
  let layout_changed () =
    refresh ();
    on_change ()
  in
  refresh ();
  let window_scroll = listen (Dom.target_of_window window) in
  let start constructor elements =
    Option.map
      (fun constructor ->
        let observer = create constructor layout_changed in
        List.iter (observe_element observer) elements;
        observer)
      (constructor window)
  in
  let intersection = start intersection_observer [ content ] in
  let resize = start resize_observer [ scroller; content ] in
  fun () ->
    listeners := reconcile [] !listeners;
    Input.remove window_scroll;
    Option.iter disconnect intersection;
    Option.iter disconnect resize
