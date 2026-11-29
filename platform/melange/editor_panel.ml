(* Panel groups based on CodeMirror View's panel.ts, MIT licensed. *)
module View = Codemirror_ml_view
module State = Codemirror_ml_state
module Panel = View.Panel

type group = { element : Dom.element; container : Dom.element option }

type t = {
  editor : Dom.element;
  mutable top : group option;
  mutable bottom : group option;
}

type class_list

external classes : Dom.element -> class_list = "classList" [@@mel.get]
external add_class : class_list -> string -> unit = "add" [@@mel.send]

let create ~editor = { editor; top = None; bottom = None }
let node = Dom.node_of_element
let same a b = Dom.same_node (node a) (node b)

let detach element =
  let node = node element in
  Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node)

let sync_children group elements =
  let rec sync cursor = function
    | element :: rest ->
        let child = node element in
        if Option.exists (Dom.same_node child) cursor then
          sync (Dom.next_sibling child) rest
        else (
          Dom.insert_before group child ~before:cursor;
          sync cursor rest)
    | [] ->
        Option.iter
          (fun child ->
            let next = Dom.next_sibling child in
            Dom.remove_child group child;
            sync next [])
          cursor
  in
  sync (Dom.first_child group) elements

let sync host placement ~container ~previous:_ children =
  let top = placement = Panel.Top in
  let before = if top then host.top else host.bottom in
  let group =
    match children with
    | [] ->
        Option.iter (fun group -> detach group.element) before;
        None
    | _ ->
        let parent = node (Option.value container ~default:host.editor) in
        let element =
          match before with
          | Some group -> group.element
          | None ->
              let document = Option.get (Dom.owner_document parent) in
              let element = Dom.create_element document "div" in
              add_class (classes element) "cm-panels";
              add_class (classes element)
                (if top then "cm-panels-top" else "cm-panels-bottom");
              element
        in
        let group = node element in
        if not (Option.exists (Dom.same_node parent) (Dom.parent group)) then
          Dom.insert_before parent group
            ~before:(if top then Dom.first_child parent else None);
        sync_children group children;
        List.iter (fun child -> add_class (classes child) "cm-panel") children;
        Some { element; container }
  in
  if top then host.top <- group else host.bottom <- group

include Panel.Make (struct
  type node = Dom.element
  type host = t

  let same _host = same
  let sync = sync
end)

let covered (host : t) =
  let surface = function
    | Some { element; container = None } ->
        let bounds = Geometry.element_box element in
        let top = Geometry.top bounds and bottom = Geometry.bottom bounds in
        if top < bottom then
          Some
            (Panel.Editor
               ( node element,
                 {
                   left = Geometry.left bounds;
                   right = Geometry.right bounds;
                   top;
                   bottom;
                 } ))
        else None
    | _ -> None
  in
  Option.to_list
    (Panel.covered_margins ~top:(surface host.top) ~bottom:(surface host.bottom))
