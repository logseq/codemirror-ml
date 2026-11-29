(* Lookup rules from CodeMirror view 6.44.2 src/tile.ts. Copyright (C)
   2018-2021 by Marijn Haverbeke and others, MIT license. *)

type 'node block = { tile : 'node Tile.t; leaves : 'node Tile.t array }
type 'node entry = { top : 'node Tile.t; blocks : 'node block array }
type 'node t = 'node entry array
type 'node target = { tile : 'node Tile.t; offset : int }

let empty () = [||]

let entry top =
  let rec leaves rev tile =
    match Tile.content tile with
    | Tile.Mark _ -> List.fold_left leaves rev (Tile.children tile)
    | _ -> tile :: rev
  in
  let rec blocks rev tile =
    match Tile.content tile with
    | Tile.Block_wrapper _ -> List.fold_left blocks rev (Tile.children tile)
    | _ ->
        let leaves = List.fold_left leaves [] (Tile.children tile) in
        { tile; leaves = Array.of_list (List.rev leaves) } :: rev
  in
  { top; blocks = Array.of_list (List.rev (blocks [] top)) }

let tile entry = entry.top

let build entries =
  let empty entry = Array.length entry.blocks = 0 in
  let entries =
    if List.exists empty entries then
      List.filter (fun e -> not (empty e)) entries
    else entries
  in
  Array.of_list entries

let first_index length skip =
  let rec search low high =
    if low = high then low
    else
      let mid = low + ((high - low) / 2) in
      if skip mid then search (mid + 1) high else search low mid
  in
  search 0 length

let first_block (entries : _ t) ~skip =
  let length = Array.length entries in
  let group =
    first_index length (fun index ->
        let blocks = entries.(index).blocks in
        skip blocks.(Array.length blocks - 1).tile)
  in
  if group = length then None
  else
    let blocks = entries.(group).blocks in
    let index =
      first_index (Array.length blocks - 1) (fun i -> skip blocks.(i).tile)
    in
    Some blocks.(index).tile

let first_ending_at_or_after tile_at length pos =
  first_index length (fun index -> Tile.to_ (tile_at index) < pos)

let choose ~side before after =
  match (before, after) with
  | None, after -> after
  | before, None -> before
  | Some _, Some _ -> if side < 0 then before else after

let block_target (entries : _ t) ~pos ~side =
  let length = Array.length entries in
  let first = first_ending_at_or_after (fun i -> entries.(i).top) length pos in
  let prefer (existing : _ block option) (block : _ block) =
    match (existing, Tile.content block.tile) with
    | None, _ -> Some block
    | Some old, Tile.Line _ -> (
        match Tile.content old.tile with
        | Tile.Widget _ -> Some block
        | _ -> existing)
    | _ -> existing
  in
  let rec groups index before after =
    if index = length || Tile.from entries.(index).top > pos then
      choose ~side before after
    else
      let blocks = entries.(index).blocks in
      let first =
        first_ending_at_or_after
          (fun i -> blocks.(i).tile)
          (Array.length blocks) pos
      in
      scan index blocks first before after
  and scan group blocks index before after =
    if index = Array.length blocks then groups (group + 1) before after
    else
      let block = blocks.(index) in
      let from = Tile.from block.tile and to_ = Tile.to_ block.tile in
      if from > pos then choose ~side before after
      else
        match Tile.content block.tile with
        | Tile.Gap _ -> scan group blocks (index + 1) before after
        | Tile.Widget { placement = Tile.Point { after = true }; _ }
          when -1 <= side && side <= 1 ->
            choose ~side before after
        | content ->
            let before, covers_start, covers_end =
              match content with
              | Tile.Widget { placement = Point { after }; _ } ->
                  let before =
                    if (not after) && -1 <= side && side <= 1 then None
                    else before
                  in
                  (before, false, false)
              | Tile.Widget
                  {
                    placement = Replacement { inclusive_start; inclusive_end };
                    _;
                  } ->
                  (before, inclusive_start, inclusive_end)
              | _ -> (before, true, true)
            in
            let nonempty = from < to_ in
            let before =
              if
                pos > from
                || (pos = to_ && if side < -1 then nonempty else covers_end)
              then prefer before block
              else before
            in
            let after =
              if
                pos < to_
                || (pos = from && if side > 1 then nonempty else covers_start)
              then prefer after block
              else after
            in
            scan group blocks (index + 1) before after
  in
  groups first None None

let resolve_block t ~pos ~side =
  Option.map
    (fun (block : _ block) ->
      { tile = block.tile; offset = pos - Tile.from block.tile })
    (block_target t ~pos ~side)

let inline_sides tile =
  match Tile.content tile with
  | Tile.Widget { placement = Point { after }; _ } -> (not after, after)
  | Tile.Buffer `Before -> (true, false)
  | Tile.Buffer `After | Tile.Break -> (false, true)
  | _ -> (false, false)

let hidden tile =
  match Tile.content tile with
  | Tile.Buffer _ | Tile.Break | Tile.Widget { value = None; _ } -> true
  | _ -> false

let resolve t ?on_same_line ~pos ~side () =
  Option.map
    (fun (block : _ block) ->
      let leaves = block.leaves in
      let length = Array.length leaves in
      let first = first_ending_at_or_after (Array.get leaves) length pos in
      let rec scan index before after =
        if index = length then choose ~side before after
        else
          let tile = leaves.(index) in
          let from = Tile.from tile and to_ = Tile.to_ tile in
          if from > pos then choose ~side before after
          else
            let is_before, is_after = inline_sides tile in
            let eligible_after =
              (to_ > pos || (is_after && side <= 1))
              &&
              match (after, on_same_line) with
              | None, _ -> true
              | Some previous, Some on_same_line when hidden previous ->
                  let _, points_after = inline_sides previous in
                  (side > 0 && not points_after) || on_same_line previous tile
              | _ -> false
            in
            if eligible_after then scan (index + 1) before (Some tile)
            else if
              from < pos
              || is_before && side >= -1
                 && (Option.is_none on_same_line || not (hidden tile))
            then scan (index + 1) (Some tile) after
            else scan (index + 1) before after
      in
      let tile = Option.value (scan first None None) ~default:block.tile in
      { tile; offset = pos - Tile.from tile })
    (block_target t ~pos ~side)
