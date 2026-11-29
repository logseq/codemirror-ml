(* Adapted from @codemirror/view src/viewstate.ts (6.44.2).
   Copyright Marijn Haverbeke and others, MIT. See LICENSE. *)

open Codemirror_ml_state

type t = {
  from : int;
  to_ : int;
  size : float;
  display_size : float;
  vertical : bool;
}

type context = {
  decorations : Decoration.set list;
  selection : Selection_range.t;
  scroll_head : int option;
  left : float;
  right : float;
  visible_top : float;
  visible_bottom : float;
  wrapping : bool;
  left_to_right : bool;
  line_height : float;
  line_length : float;
  char_width : float;
  visual_line_start : int -> int option;
}

let min_viewport_length = 4_000
let max_horizontal_gap = 2_000_000.
let selection_margin = 10

module Gap_widget =
  Decoration.Widget.Make
    (struct
      type t = float * bool

      let equal = ( = )
    end)
    ()

let widget = Gap_widget.content

let decorations ~scale_x ~scale_y gaps =
  let range gap =
    let scale = if gap.vertical then scale_y else scale_x in
    let size = gap.display_size /. scale in
    let estimated_height = if gap.vertical then gap.display_size else -1. in
    let widget = Gap_widget.create ~estimated_height (size, gap.vertical) in
    Decoration.range (Decoration.replace ~widget ()) ~from:gap.from ~to_:gap.to_
  in
  match gaps with
  | [] -> Decoration.none
  | _ -> Decoration.set (List.map range gaps)

let map gaps changes =
  if Change_desc.is_empty changes then gaps
  else
    List.filter_map
      (fun gap ->
        match
          Change_desc.touches_range changes ~from:gap.from ~to_:gap.to_ ()
        with
        | Untouched ->
            Some
              {
                gap with
                from = Change_desc.map_pos changes gap.from;
                to_ = Change_desc.map_pos changes gap.to_;
              }
        | Touched | Covered -> None)
      gaps

let position_at ranges total fraction =
  let rec find remaining = function
    | (from, to_) :: rest ->
        let length = to_ - from in
        if remaining <= length || rest = [] then from + min remaining length
        else find (remaining - length) rest
    | [] -> assert false
  in
  let fraction = max 0. (min 1. fraction) in
  find (int_of_float (float_of_int total *. fraction)) ranges

let fraction_at ranges total position =
  let rec find counted = function
    | (from, to_) :: _ when position <= to_ -> counted + position - from
    | (from, to_) :: rest -> find (counted + to_ - from) rest
    | [] -> counted
  in
  float_of_int (find 0 ranges) /. float_of_int total

let ensure context ~current lines =
  if not (context.wrapping || context.left_to_right) then []
  else
    let margin = if context.wrapping then 10_000 else min_viewport_length / 2 in
    let minimum_gap = margin / 2 in
    let selection = context.selection in
    let endpoints =
      let from = Selection_range.from selection in
      if Selection_range.is_empty selection then [ from ]
      else [ from; Selection_range.to_ selection ]
    in
    let inside from to_ pos = from < pos && pos < to_ in
    let check_line line_from line_to extent lower upper room current gaps ranges
        total =
      let fraction_at = fraction_at ranges total in
      let lower, upper =
        match context.scroll_head with
        | None -> ((lower -. room) /. extent, (upper +. room) /. extent)
        | Some target ->
            let target = fraction_at target in
            let room = (((upper -. lower) /. 2.) +. room) /. extent in
            (target -. room, target +. room)
      in
      let from_view = position_at ranges total lower in
      let to_view = position_at ranges total upper in
      let rec add from to_ gaps =
        if to_ - from < minimum_gap then gaps
        else
          match List.find_opt (inside from to_) endpoints with
          | Some pos ->
              let gaps = add from (pos - selection_margin) gaps in
              add (pos + selection_margin) to_ gaps
          | None ->
              let matches gap =
                gap.vertical = context.wrapping
                && abs (gap.from - from) < minimum_gap
                && abs (gap.to_ - to_) < minimum_gap
                && not (List.exists (inside gap.from gap.to_) endpoints)
              in
              let gap =
                match List.find_opt matches current with
                | Some gap -> gap
                | None ->
                    let to_ =
                      if context.wrapping && to_ < line_to then
                        match context.visual_line_start to_ with
                        | Some start
                          when start > from && start <= to_
                               && not
                                    (List.exists (inside from start) endpoints)
                          ->
                            start
                        | _ -> to_
                      else to_
                    in
                    let size =
                      extent *. (fraction_at to_ -. fraction_at from)
                    in
                    let display_size =
                      if context.wrapping then size
                      else min size max_horizontal_gap
                    in
                    {
                      from;
                      to_;
                      size;
                      display_size;
                      vertical = context.wrapping;
                    }
              in
              gap :: gaps
      in
      let gaps = add line_from from_view gaps in
      add to_view line_to gaps
    in
    (* Consume old gaps in order so checking many overlong lines does not
       compare every candidate with every gap in the viewport. *)
    let rec split_gaps from to_ collected = function
      | gap :: rest when gap.from < from -> split_gaps from to_ collected rest
      | gap :: rest when gap.from < to_ ->
          let collected =
            if gap.to_ <= to_ then gap :: collected else collected
          in
          split_gaps from to_ collected rest
      | rest -> (List.rev collected, rest)
    in
    let rec visit (gaps, remaining) (line : Heightmap.block_info) =
      match line.content with
      | Composite blocks -> List.fold_left visit (gaps, remaining) blocks
      | Text _ when line.length >= 2 * margin ->
          let line_from = line.from and line_to = Heightmap.block_end line in
          let ranges =
            View_state_decoration.visible_spans context.decorations
              ~from:line_from ~to_:line_to
          in
          let total =
            List.fold_left
              (fun count (from, to_) -> count + to_ - from)
              0 ranges
          in
          let current, remaining = split_gaps line_from line_to [] remaining in
          if total < 2 * margin then (gaps, remaining)
          else
            let extent, lower, upper, room =
              if context.wrapping then
                ( line.height,
                  context.visible_top -. line.top,
                  context.visible_bottom -. line.top,
                  float_of_int margin /. context.line_length
                  *. context.line_height )
              else
                let extent = float_of_int total *. context.char_width in
                let offset =
                  if extent <= max_horizontal_gap then 0.
                  else
                    List.fold_left
                      (fun offset old ->
                        if
                          old.size <> old.display_size
                          && (float_of_int old.from *. context.char_width)
                             +. offset
                             < context.left
                        then old.size -. old.display_size
                        else offset)
                      0. current
                in
                ( extent,
                  context.left +. offset,
                  context.right +. offset,
                  float_of_int margin *. context.char_width )
            in
            if extent <= 0. then (gaps, remaining)
            else
              ( check_line line_from line_to extent lower upper room current
                  gaps ranges total,
                remaining )
      | _ -> (gaps, remaining)
    in
    List.fold_left visit ([], current) lines |> fst |> List.rev
