(* Adapted from @codemirror/view src/heightmap.ts, src/extension.ts and
   src/viewstate.ts (6.44.2). Copyright Marijn Haverbeke and others, MIT. *)

open Codemirror_ml_state

let point_sets = List.map Decoration.indexed_ranges

let gaps_keep_positions diff =
  let unchanged = ref true in
  Change_desc.iter_gaps diff (fun from_a from_b _ ->
      if from_a <> from_b then unchanged := false);
  !unchanged

let decoration_changes ~old_sets ~new_sets diff =
  if List.equal ( == ) old_sets new_sets && gaps_keep_positions diff then []
  else
    let reversed = ref [] in
    let add from to_ =
      reversed :=
        match !reversed with
        | (previous, stop) :: rest when stop + 5 >= from ->
            (previous, max stop to_) :: rest
        | rest -> (from, to_) :: rest
    in
    let relevant =
      Option.fold ~none:false ~some:(fun value ->
          Decoration.height_relevant (Range_value.payload value))
    in
    Range_set.compare ~min_point_size:0 ~old_sets:(point_sets old_sets)
      ~new_sets:(point_sets new_sets) ~text_diff:diff
      {
        compare_range = (fun _ _ _ _ -> ());
        compare_point =
          (fun from to_ a b ->
            if from < to_ || relevant a || relevant b then add from to_);
        bound_change = None;
      };
    List.rev !reversed

let height_changes ~old_sets ~new_sets diff =
  let edits = ref [] in
  Change_desc.iter_changed_ranges diff (fun from_a to_a from_b to_b ->
      edits := { Heightmap.from_a; to_a; from_b; to_b } :: !edits);
  let edits = List.rev !edits in
  match decoration_changes ~old_sets ~new_sets diff with
  | [] -> edits
  | decorations ->
      (* Decoration changes are discovered in unchanged sections, in new
         coordinates. An edit absorbed between two decoration changes
         advances the offset used to recover their old endpoints. *)
      let open Heightmap in
      let rec offset_through offset to_b = function
        | edit :: rest when edit.from_b <= to_b ->
            offset_through (edit.to_a - edit.to_b) to_b rest
        | _ -> offset
      in
      let rec combine reversed offset edits decorations =
        let consume from_b =
          let from_a = from_b + offset in
          extend reversed offset
            { from_a; to_a = from_a; from_b; to_b = from_b }
            edits decorations
        in
        match (edits, decorations) with
        | [], [] -> List.rev reversed
        | edit :: _, (from, _) :: _ -> consume (min edit.from_b from)
        | edit :: _, [] -> consume edit.from_b
        | [], (from, _) :: _ -> consume from
      and extend reversed offset range edits decorations =
        match (edits, decorations) with
        | _, (from, stop) :: rest when from <= range.to_b ->
            let to_b = max range.to_b stop in
            let offset = offset_through offset to_b edits in
            let range =
              { range with to_b; to_a = max range.to_a (stop + offset) }
            in
            extend reversed offset range edits rest
        | edit :: rest, _ when edit.from_b <= range.to_b ->
            let range =
              {
                range with
                to_b = max range.to_b edit.to_b;
                to_a = max range.to_a edit.to_a;
              }
            in
            extend reversed (edit.to_a - edit.to_b) range rest decorations
        | _ -> combine (range :: reversed) offset edits decorations
      in
      combine [] 0 edits decorations

let visible_spans sets ~from ~to_ =
  let reversed = ref [] in
  let _ =
    Range_set.spans ~min_point_size:20 (point_sets sets) ~from ~to_
      {
        span = (fun from to_ _ _ -> reversed := (from, to_) :: !reversed);
        point = (fun _ _ _ _ _ _ -> ());
      }
  in
  List.rev !reversed
