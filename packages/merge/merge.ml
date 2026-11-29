(* Adapted from @codemirror/merge 6.13.0, src/merge.ts and src/mergeview.ts,
   at d206cc871bf9f8bdaaa46e1030265da8bce468b5 (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
open State

type side = A | B
type markers = unit View.Gutter.marker Range_set.t

type chunk_decoration = {
  decorations : View.Decoration.range list;
  gutter : unit View.Gutter.marker Range.t list;
}

type config = {
  side : side;
  sibling : (unit -> View.Editor_view.t option) option;
  highlight_changes : bool;
  mark_gutter : bool;
  override_chunk : (Editor_state.t -> Chunk.t -> chunk_decoration option) option;
}

let config =
  Facet.define
    ~combine:(function first :: _ -> Some first | [] -> None)
    ~compare:(fun left right ->
      match (left, right) with
      | Some left, Some right -> left == right
      | None, None -> true
      | _ -> false)
    ()

let set_chunks = State_effect.define ()
let compute_chunks = Facet.define_list ()

let chunks_field =
  State_field.define
    ~create:(fun _ -> [])
    ~update:(fun current tr ->
      let current =
        List.fold_left
          (fun current item ->
            Option.value (State_effect.get set_chunks item) ~default:current)
          current (Transaction.effects tr)
      in
      List.fold_left
        (fun current compute -> compute current tr)
        current
        (Editor_state.facet (Transaction.state tr) compute_chunks))
    ()

let get_chunks state =
  Option.map
    (fun chunks ->
      ( chunks,
        Option.map (fun conf -> conf.side) (Editor_state.facet state config) ))
    (Editor_state.field_opt state chunks_field)

let bounds side (chunk : Chunk.t) =
  match side with
  | A -> (chunk.from_a, chunk.to_a)
  | B -> (chunk.from_b, chunk.to_b)

let end_pos = function A -> Chunk.end_a | B -> Chunk.end_b
let other_side = function A -> B | B -> A
let default_diff_config = Diff.config ~scan_limit:500 ()

let rec changed_chunk_at side chunks pos =
  match chunks with
  | chunk :: rest ->
      let from, _ = bounds side chunk in
      if from > pos then None
      else if end_pos side chunk >= pos then Some chunk
      else changed_chunk_at side rest pos
  | [] -> None

let copy_change ~source ~source_side ~destination chunk =
  let src_from, src_to = bounds source_side chunk in
  let from, to_ = bounds (other_side source_side) chunk in
  let length = Text.length destination in
  let insert =
    Editor_state.slice_doc source ~from:src_from
      ~to_:(max src_from (src_to - 1))
      ()
  in
  let insert =
    if src_from <> src_to && to_ <= length then
      Utf16.append insert (Editor_state.line_break source)
    else insert
  in
  Change_set.Edit
    { from; to_ = Some (min length to_); insert = Some (String insert) }

let move_by_chunk ~forward ~state ~dispatch =
  match get_chunks state with
  | Some ((first :: rest as chunks), Some side) ->
      let selection = Editor_state.selection state in
      let head = Selection_range.head (Editor_selection.main selection) in
      let rec find previous last = function
        | [] -> (previous, last, [])
        | chunk :: following as remaining ->
            let from, _ = bounds side chunk in
            if head < from then (previous, last, remaining)
            else find last (Some chunk) following
      in
      let previous, last, remaining = find None None chunks in
      let inside =
        Option.fold ~none:false
          ~some:(fun chunk -> head <= snd (bounds side chunk))
          last
      in
      if inside && rest = [] then false
      else
        let next =
          if forward then
            match remaining with chunk :: _ -> chunk | [] -> first
          else
            let candidate = if inside then previous else last in
            match candidate with
            | Some chunk -> chunk
            | None -> List.fold_left (fun _ chunk -> chunk) first rest
        in
        let from, to_ = bounds side next in
        let effects =
          [
            View.Editor_view.scroll_into_view
              (Selection_range.range ~anchor:to_ from);
          ]
        in
        dispatch
          (Editor_state.update state
             [
               Transaction.spec
                 ~selection:(Editor_selection.single from)
                 ~effects ~user_event:"select.byChunk" ();
             ]);
        true
  | _ -> false

let go_to_next_chunk = move_by_chunk ~forward:true
let go_to_previous_chunk = move_by_chunk ~forward:false
