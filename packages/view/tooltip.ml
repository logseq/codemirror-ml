(* Adapted from @codemirror/view 6.44.2, src/tooltip.ts, at
   139478818ccfd18b2625d3b6a7e5449087065225. MIT license. *)

module Surface = View_host.Tooltip_surface

type 'view contents = {
  content : Surface.content;
  offset : View_host.point option;
  coords : (int -> View_host.rect option) option;
  overlap : bool option;
  resize : bool option;
  mount : ('view -> unit) option;
  update : ('view View_update.t -> unit) option;
  destroy : (unit -> unit) option;
  positioned : (View_host.rect -> unit) option;
}

let contents ?offset ?coords ?overlap ?resize ?mount ?update ?destroy
    ?positioned content =
  {
    content;
    offset;
    coords;
    overlap;
    resize;
    mount;
    update;
    destroy;
    positioned;
  }

type 'view t = {
  pos : int;
  end_ : int option;
  above : bool;
  strict_side : bool;
  arrow : bool;
  clip : bool;
  create : 'view -> 'view contents;
}

let make ?end_ ?(above = false) ?(strict_side = false) ?(arrow = false)
    ?(clip = true) ~pos create =
  { pos; end_; above; strict_side; arrow; clip; create }

type 'view config = {
  position : Surface.position option;
  parent : Surface.payload option;
  space : ('view -> View_host.rect) option;
}

let config ?position ?parent ?space () = { position; parent; space }

let combine_config values =
  let first get = List.find_map get values in
  {
    position = first (fun value -> value.position);
    parent = first (fun value -> value.parent);
    space = first (fun value -> value.space);
  }

type side = Before | After

type 'view hover_result =
  | Immediate of 'view t list
  | Async of ((('view t list, exn) result -> unit) -> unit -> unit)

type hide_on_change = Never | Any_change | Touch

type placement_options = {
  above : bool;
  strict_side : bool;
  arrow : bool;
  clip : bool;
  overlap : bool;
  resize : bool;
  offset : View_host.point;
}

let place ~(geometry : Surface.geometry) ~position ~direction ~line_height
    ~(occupied : View_host.rect list) ~(anchor : View_host.rect option) ~width
    ~height (options : placement_options) =
  let { Surface.visible; space; parent; scale; fixed_left; _ } = geometry in
  match anchor with
  | None -> (options.above, None)
  | Some pos
    when options.clip
         && (pos.bottom <= max visible.top space.top
            || pos.top >= min visible.bottom space.bottom
            || pos.right < max visible.left space.left -. 0.1
            || pos.left > min visible.right space.right +. 0.1) ->
      (options.above, None)
  | Some pos ->
      let ltr = direction = View_host.Left_to_right in
      let arrow_size = if options.arrow then 7. else 0. in
      let arrow_offset = if options.arrow then 14. else 0. in
      let offset_x = if ltr then options.offset.x else -.options.offset.x in
      let ideal_left =
        if ltr then pos.left -. arrow_offset +. offset_x
        else pos.left -. width +. arrow_offset +. offset_x
      in
      let left =
        if width > space.right -. space.left && not ltr then
          space.right -. width
        else max space.left (min ideal_left (space.right -. width))
      in
      let room_above = pos.top -. space.top in
      let room_below = space.bottom -. pos.bottom in
      let room above = if above then room_above else room_below in
      let above =
        if
          (not options.strict_side)
          && room options.above < height +. arrow_size +. options.offset.y
          && options.above = (room_below > room_above)
        then not options.above
        else options.above
      in
      let space_vert = room above -. arrow_size in
      let shrink = options.resize && space_vert < height in
      if shrink && space_vert < line_height then (above, None)
      else
        let height = if shrink then space_vert else height in
        let right = left +. width in
        let top =
          if above then pos.top -. height -. arrow_size -. options.offset.y
          else pos.bottom +. arrow_size +. options.offset.y
        in
        let top =
          if options.overlap then top
          else
            List.fold_left
              (fun top (box : View_host.rect) ->
                if
                  box.left < right && box.right > left
                  && box.top < top +. height
                  && box.bottom > top
                then
                  if above then box.top -. height -. 2. -. arrow_size
                  else box.bottom +. arrow_size +. 2.
                else top)
              top occupied
        in
        let local_x, local_y =
          match position with
          | Surface.Fixed -> (left -. fixed_left, top)
          | Absolute -> (left -. parent.left, top -. parent.top)
        in
        let scale_x = max Float.epsilon scale.x in
        let scale_y = max Float.epsilon scale.y in
        let placed : Surface.placement =
          {
            left = local_x /. scale_x;
            top = local_y /. scale_y;
            height = (if shrink then Some (height /. scale_y) else None);
            above;
            arrow_left = (pos.left +. offset_x -. (left +. 7.)) /. scale_x;
            width = width /. scale_x;
            visible_height = height /. scale_y;
          }
        in
        let occupied =
          if options.overlap then None
          else Some { View_host.left; right; top; bottom = top +. height }
        in
        (above, Some (placed, occupied))
