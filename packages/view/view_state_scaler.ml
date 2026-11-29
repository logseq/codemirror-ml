(* Adapted from @codemirror/view src/viewstate.ts (6.44.2).
   Copyright Marijn Haverbeke and others, MIT. See LICENSE. *)

type segment = {
  from : int;
  to_ : int;
  top : float;
  bottom : float;
  pixel_top : float;
  pixel_bottom : float;
}

type t = Identity | Scaled of float * segment list

let identity = Identity
let max_height = 7_000_000.

let create ~height windows =
  if height <= max_height then Identity
  else
    let preserved =
      List.fold_left
        (fun sum (_, _, top, bottom) -> sum +. (bottom -. top))
        0. windows
    in
    let compressed = height -. preserved in
    if compressed < 10. || preserved >= max_height then Identity
    else
      let scale = (max_height -. preserved) /. compressed in
      let _, _, segments =
        List.fold_left
          (fun (base, pixel_base, segments) (from, to_, top, bottom) ->
            let pixel_top = pixel_base +. ((top -. base) *. scale) in
            let pixel_bottom = pixel_top +. (bottom -. top) in
            let segment = { from; to_; top; bottom; pixel_top; pixel_bottom } in
            (bottom, pixel_bottom, segment :: segments))
          (0., 0., []) windows
      in
      Scaled (scale, List.rev segments)

let equal a b =
  match (a, b) with
  | Identity, Identity -> true
  | Scaled (a, a_segments), Scaled (b, b_segments) ->
      a = b
      && List.equal
           (fun a b -> a.from = b.from && a.to_ = b.to_)
           a_segments b_segments
  | _ -> false

let to_pixels t y =
  match t with
  | Identity -> y
  | Scaled (scale, segments) ->
      let rec loop base pixel_base = function
        | segment :: rest when y >= segment.top ->
            if y <= segment.bottom then segment.pixel_top +. (y -. segment.top)
            else loop segment.bottom segment.pixel_bottom rest
        | _ -> pixel_base +. ((y -. base) *. scale)
      in
      loop 0. 0. segments

let of_pixels t y =
  match t with
  | Identity -> y
  | Scaled (scale, segments) ->
      let rec loop base pixel_base = function
        | segment :: rest when y >= segment.pixel_top ->
            if y <= segment.pixel_bottom then
              segment.top +. (y -. segment.pixel_top)
            else loop segment.bottom segment.pixel_bottom rest
        | _ -> base +. ((y -. pixel_base) /. scale)
      in
      loop 0. 0. segments
