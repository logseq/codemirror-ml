(* Coordinate rules from CodeMirror View 6.44.2 src/editorview.ts and
   src/cursor.ts. Copyright (C) Marijn Haverbeke and others. MIT license. *)

module View = Codemirror_ml_view
module State = Codemirror_ml_state
module Bidi = View.Bidi

type line_order = State.Text.line_bounds * Bidi.direction * Bidi.span array

let span ((line, _, spans) : line_order) ~pos ~side =
  spans.(Bidi.find_span spans ~index:(pos - line.from) ~level:None ~assoc:side)

let caret ((line, base, _) as order : line_order) ~pos ~side =
  let span = span order ~pos ~side in
  let direction = Bidi.direction_of_span span in
  let pos, side =
    if direction = base || line.from = line.to_ then (pos, side)
    else if pos = line.to_ && side > 0 then (line.from + span.from, 1)
    else if pos = line.from && side < 0 then (line.from + span.to_, -1)
    else (pos, side)
  in
  (pos, side, direction = Bidi.Rtl)

type scan = {
  x : float;
  mutable y : float;
  base : Bidi.direction;
  line_order : int -> line_order;
  mutable current : line_order;
}

let scan ({ x; y } : View.View_host.point) ~line_order ~pos =
  let ((_, base, _) as current) = line_order pos in
  { x; y; base; line_order; current }

let order_at scan pos =
  let line, _, _ = scan.current in
  if pos < line.from || pos > line.to_ then scan.current <- scan.line_order pos;
  scan.current

let span_at scan ~pos ~side = span (order_at scan pos) ~pos ~side

let in_base_order scan ~pos ~side =
  let level = if scan.base = Bidi.Ltr then 0 else 1 in
  (span_at scan ~pos ~side).level = level

let bidi_between scan from to_ =
  let line, _, spans = order_at scan from in
  Array.length spans > 1
  || (not (in_base_order scan ~pos:from ~side:1))
  || line.from + spans.(0).to_ < to_

let nearest scan positions get_rects =
  let last = Array.length positions - 1 in
  let bidi = bidi_between scan positions.(0) positions.(last) in
  let rec search ~adjusted =
    let above = ref None and below = ref None and closest = ref None in
    let closest_distance = ref infinity in
    (* The order of bidi runs need not be the screen order. Narrow the
       interval only at base-level spans and visit each midpoint at most once. *)
    let seen = Hashtbl.create 8 in
    let rec unused ~low ~high ~mid index =
      if index = mid then None
      else if not (Hashtbl.mem seen index) then Some index
      else unused ~low ~high ~mid (if index + 1 = high then low else index + 1)
    in
    let rec visit low high =
      if low < high && !closest_distance > 0. then
        let mid = low + ((high - low) / 2) in
        let candidate =
          if not (Hashtbl.mem seen mid) then Some mid
          else unused ~low ~high ~mid (if mid + 1 = high then low else mid + 1)
        in
        match candidate with
        | None -> ()
        | Some i ->
            Hashtbl.add seen i ();
            let side = ref 0 in
            Option.iter
              (fun rects ->
                let count = Geometry.length rects in
                for j = 0 to count - 1 do
                  match Geometry.get rects j with
                  | None -> ()
                  | Some rect ->
                      let left = Geometry.left rect
                      and right = Geometry.right rect in
                      let top = Geometry.top rect
                      and bottom = Geometry.bottom rect in
                      if left <> right || count = 1 then (
                        if bottom < scan.y then (
                          if
                            Option.fold ~none:true
                              ~some:(fun old -> Geometry.bottom old < bottom)
                              !above
                          then above := Some rect;
                          side := 1)
                        else if top > scan.y then (
                          if
                            Option.fold ~none:true
                              ~some:(fun old -> Geometry.top old > top)
                              !below
                          then below := Some rect;
                          side := -1)
                        else
                          let offset =
                            if scan.x < left then scan.x -. left
                            else if scan.x > right then scan.x -. right
                            else 0.
                          in
                          let distance = abs_float offset in
                          if distance < !closest_distance then (
                            closest := Some (i, rect);
                            closest_distance := distance);
                          if offset <> 0. then
                            side :=
                              if offset < 0. = (scan.base = Bidi.Ltr) then -1
                              else 1)
                done)
              (get_rects i);
            if
              !side = -1
              && ((not bidi) || in_base_order scan ~pos:positions.(i) ~side:1)
            then visit low i
            else if
              !side = 1
              && ((not bidi)
                 || in_base_order scan ~pos:positions.(i + 1) ~side:(-1))
            then visit (i + 1) high
            else visit low high
    in
    visit 0 last;
    match !closest with
    | None -> (
        let nearest_row =
          match (!above, !below) with
          | None, rect | rect, None -> rect
          | Some above, Some below ->
              if scan.y -. Geometry.bottom above < Geometry.top below -. scan.y
              then Some above
              else Some below
        in
        match nearest_row with
        | None -> (0, false)
        | Some rect ->
            scan.y <- (Geometry.top rect +. Geometry.bottom rect) /. 2.;
            search ~adjusted:true)
    | Some (index, rect) -> (
        let top = Geometry.top rect and bottom = Geometry.bottom rect in
        let next_y =
          if adjusted || !closest_distance = 0. then None
          else
            match (!above, !below) with
            | Some above, _
              when Geometry.bottom above > ((top *. 2.) +. bottom) /. 3. ->
                Some (Geometry.bottom above -. 1.)
            | _, Some below
              when Geometry.top below < (top +. (2. *. bottom)) /. 3. ->
                Some (Geometry.top below +. 1.)
            | _ -> None
        in
        match next_y with
        | Some y ->
            scan.y <- y;
            search ~adjusted:true
        | None ->
            let direction =
              if bidi then
                Bidi.direction_of_span
                  (span_at scan ~pos:positions.(index) ~side:1)
              else scan.base
            in
            let midpoint = (Geometry.left rect +. Geometry.right rect) /. 2. in
            (index, scan.x > midpoint = (direction = Bidi.Ltr)))
  in
  search ~adjusted:false
