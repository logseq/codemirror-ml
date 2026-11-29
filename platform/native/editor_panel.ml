module View = Codemirror_ml_view
module State = Codemirror_ml_state
module Panel = View.Panel

module Make (Node : sig
  type t
end) =
struct
  type node = Node.t

  type t = {
    root : node Surface.slot -> node;
    insert : parent:node -> before:node option -> node -> unit;
    detach : node -> unit;
    rect : node -> Geometry.rect option;
    surface_same : node -> node -> bool;
    mutable top : node option;
    mutable bottom : node option;
  }

  let create (surface : (_, node) Surface.t) =
    {
      root = surface.root;
      insert = surface.insert;
      detach = surface.detach;
      rect = surface.rect;
      surface_same = surface.same;
      top = None;
      bottom = None;
    }

  let sync host placement ~container ~previous children =
    List.iter
      (fun node ->
        if not (List.exists (host.surface_same node) children) then
          host.detach node)
      previous;
    let internal =
      match children with
      | [] -> None
      | _ ->
          let top = placement = Panel.Top in
          let slot =
            match container with
            | Some node -> Surface.External node
            | None -> Surface.Panel (if top then `Top else `Bottom)
          in
          let parent = host.root slot in
          List.iter (host.insert ~parent ~before:None) children;
          if Option.is_none container then Some parent else None
    in
    match placement with
    | Panel.Top -> host.top <- internal
    | Panel.Bottom -> host.bottom <- internal

  include Panel.Make (struct
    type node = Node.t
    type host = t

    let same host = host.surface_same
    let sync = sync
  end)

  let covered (host : t) =
    let surface root =
      Option.bind root (fun node ->
          Option.map
            (fun (rect : Geometry.rect) ->
              Panel.Editor
                ( node,
                  {
                    left = rect.left;
                    right = rect.right;
                    top = rect.top;
                    bottom = rect.bottom;
                  } ))
            (host.rect node))
    in
    Option.to_list
      (Panel.covered_margins ~top:(surface host.top)
         ~bottom:(surface host.bottom))
end
