(* Portions adapted from CodeMirror autocomplete 6.20.4 (MIT).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

open Completion

type ('state, 'view, 'node, 'changes) active_result =
  { activation : activation
  ; limit : int
  ; data : ('state, 'view, 'node, 'changes) source_result
  ; range : int * int
  }

let receive ~activation ~query_pos (data : (_, _, _, _) source_result) =
  let limit = min query_pos (data.from + if activation = Explicit then 0 else 1) in
  { activation; limit; data; range = (data.from, Option.value data.to_ ~default:query_pos) }

let active_range active = active.range
let active_result active = active.data

type ('state, 'view, 'node, 'changes) active =
  | Inactive
  | Pending of activation
  | Ready of ('state, 'view, 'node, 'changes) active_result

type interaction = Typing of { activate : bool } | Backspace | Reset of { activate : bool } | Other
type association = Default_association | After

type ('state, 'changes) transaction =
  { state_after : 'state
  ; cursor_before : int
  ; cursor_after : int
  ; changes : 'changes
  ; doc_changed : bool
  ; interaction : interaction
  ; slice : 'state -> from:int -> to_:int -> text
  ; map_pos : association -> int -> int
  ; touches : from:int -> to_:int -> bool
  }

let map_result tr data =
  match data.map with
  | Some map when tr.doc_changed -> map data tr.changes
  | _ -> Some data

let map_range tr (from, to_) =
  (tr.map_pos Default_association from, tr.map_pos After to_)

let update_ready tr ~backspace ~activate ready =
  let old_from, _ = ready.range in
  let from, to_ = map_range tr ready.range in
  let data = map_result tr ready.data in
  let cursor = tr.cursor_after in
  let dropped = if activate then Pending Implicit else Inactive in
  if cursor > to_ || (backspace && (tr.cursor_before = old_from || cursor < ready.limit)) then dropped
  else
    match data with
    | None -> dropped
    | Some data ->
      let limit = tr.map_pos Default_association ready.limit in
      let valid =
        match data.valid_for with
        | Some valid -> valid (tr.slice tr.state_after ~from ~to_) ~from ~to_ tr.state_after
        | None -> false
      in
      if valid then Ready { ready with limit; data; range = (from, to_) }
      else
        let updated =
          Option.bind data.update (fun update ->
            let context =
              { state = tr.state_after
              ; pos = cursor
              ; activation = Implicit
              ; view = None
              ; aborted = (fun () -> false)
              ; on_abort = (fun ~on_doc_change:_ _ -> ())
              }
            in
            update data ~from ~to_ context)
        in
        match updated with
        | None -> Pending ready.activation
        | Some data ->
          Ready { ready with limit; data; range = (data.from, Option.value data.to_ ~default:cursor) }

let update_active tr active =
  match tr.interaction, active with
  | Reset { activate }, _ -> if activate then Pending Implicit else Inactive
  | Typing { activate = true }, Inactive -> Pending Implicit
  | Typing { activate }, Ready ready -> update_ready tr ~backspace:false ~activate ready
  | Backspace, Ready ready -> update_ready tr ~backspace:true ~activate:false ready
  | Other, Ready ready when tr.doc_changed ->
    let from, to_ = ready.range in
    if tr.touches ~from ~to_ then Inactive
    else
      (match map_result tr ready.data with
             | None -> Inactive
             | Some data ->
               let limit = tr.map_pos Default_association ready.limit in
               let mapped_from = tr.map_pos Default_association from in
               let mapped_to = tr.map_pos After to_ in
               if data == ready.data && limit = ready.limit && mapped_from = from && mapped_to = to_
               then active
               else Ready { ready with limit; data; range = (mapped_from, mapped_to) })
  | Other, Pending _ when tr.doc_changed &&
                          tr.touches ~from:tr.cursor_after ~to_:tr.cursor_after -> Inactive
  | _ -> active

let clear_unmatched ~has_dialog sources =
  let is_pending = function Pending _ -> true | Inactive | Ready _ -> false in
  let is_ready = function Ready _ -> true | Inactive | Pending _ -> false in
  if has_dialog || List.exists is_pending sources || not (List.exists is_ready sources) then sources
  else List.map (fun _ -> Inactive) sources

let rec same_results previous current =
  previous == current ||
  match previous, current with
  | (Inactive | Pending _) :: rest, _ -> same_results rest current
  | _, (Inactive | Pending _) :: rest -> same_results previous rest
  | Ready before :: before_rest, Ready after :: after_rest ->
    before.data == after.data && same_results before_rest after_rest
  | [], [] -> true
  | [], Ready _ :: _ | Ready _ :: _, [] -> false

let needs_rerank ~selection_set ~published ~touches ~previous ~current =
  selection_set || published ||
  List.exists
    (function
      | Ready { range = (from, to_); _ } -> touches ~from ~to_
      | Inactive | Pending _ -> false)
    current ||
  not (same_results previous current)

type ('source, 'state, 'view, 'node, 'changes) input =
  { source : 'source; result : ('state, 'view, 'node, 'changes) source_result; pattern : text }

type ('source, 'view, 'node) ranked =
  { completion : ('view, 'node) t
  ; source : 'source
  ; highlights : Filter.span list
  ; score : float
  }

let truthy_number number = not (Float.is_nan number || number = 0.)
let boost item = match item.boost with Some value when truthy_number value -> value | _ -> 0.

let section_of item =
  match item.section with
  | None -> None
  | Some (Name name) when Array.length name = 0 -> None
  | Some (Name name) -> Some { name; rank = Default; header = None }
  | Some (Section section) -> Some section

let compare_text a b =
  let length_a = Array.length a and length_b = Array.length b in
  let rec loop index =
    if index = length_a || index = length_b then Int.compare length_a length_b
    else if a.(index) = b.(index) then loop (index + 1)
    else Int.compare a.(index) b.(index)
  in
  loop 0

module Section_names = Map.Make (struct
  type t = text
  let compare = compare_text
end)

let js_difference_order difference =
  if difference < 0. then -1 else if difference > 0. then 1 else 0

let numeric_rank = function Numeric rank -> rank | _ -> 1e9

let compare_section ~dynamic a b =
  let ranking =
    match a.rank, b.rank with
    | Dynamic, Dynamic ->
      (* The pinned scorer initializes this map from filtered options only. *)
      (match dynamic with
       | None -> invalid_arg "Autocomplete.State.rank: dynamic sections require a filtered score"
       | Some scores ->
         let score name = Option.value (Section_names.find_opt name scores) ~default:Float.nan in
         js_difference_order (score b.name -. score a.name))
    | _ -> 0
  in
  if ranking <> 0 then ranking
  else
    let ranking = js_difference_order (numeric_rank a.rank -. numeric_rank b.rank) in
    if ranking <> 0 then ranking else compare_text a.name b.name

let same_apply a b =
  match a, b with
  | Default_label, Default_label -> true
  | Insert_text a, Insert_text b -> a = b
  | Custom a, Custom b -> a == b
  | _ -> false

let duplicates a b =
  a.label = b.label && a.detail = b.detail
  && (a.kind = None || b.kind = None || a.kind = b.kind)
  && same_apply a.apply b.apply && a.boost = b.boost

let nonempty = function Some text -> Array.length text > 0 | None -> false

let richness item =
  let apply =
    match item.apply with
    | Default_label -> 0.
    | Insert_text text when Array.length text = 0 -> 0.
    | Insert_text _ | Custom _ -> 10.
  in
  let info = match item.info with None -> 0. | Some (Text text) when Array.length text = 0 -> 0. | Some _ -> 5. in
  (boost item *. 100.) +. apply +. info +. (if nonempty item.kind then 1. else 0.)

let deduplicate sorted =
  let length = Array.length sorted in
  if length = 0 then []
  else
    let previous = ref sorted.(0).completion and unique = ref 1 in
    for i = 1 to length - 1 do
      let current = sorted.(i) in
      let item = current.completion in
      if duplicates !previous item then (
        if richness item > richness !previous then sorted.(!unique - 1) <- current)
      else (
        sorted.(!unique) <- current;
        incr unique);
      previous := item
    done;
    let output = ref [] in
    for i = !unique - 1 downto 0 do
      output := sorted.(i) :: !output
    done;
    !output

let rank ~unicode ~strict ~compare_completions inputs =
  let sections = ref Section_names.empty in
  let section_order = ref [] and dynamic = ref None in
  let total = ref 0 and options = ref [] in
  let add ~filtered source completion score highlights =
    incr total;
    options := { completion; source; score; highlights } :: !options;
    match section_of completion with
    | None -> ()
    | Some definition ->
      let name = definition.name in
      if not (Section_names.mem name !sections) then (
        sections := Section_names.add name () !sections;
        section_order := definition :: !section_order);
      if filtered && definition.rank = Dynamic then (
        let scores = Option.value !dynamic ~default:Section_names.empty in
        let existing = Section_names.find_opt name scores in
        let previous =
          match existing with
          | Some value when truthy_number value -> value
          | _ -> -1e9
        in
        let score = max score previous in
        if existing <> Some score then
          dynamic := Some (Section_names.add name score scores))
  in
  List.iter
    (fun (input : (_, _, _, _, _) input) ->
      let data = input.result in
      let custom item ranges =
        match data.get_match with Some get_match -> get_match item ranges | None -> []
      in
      match data.filter with
      | Unfiltered ->
        List.iter
          (fun item -> add ~filtered:false input.source item (1e9 -. float_of_int !total) (custom item None))
          data.options
      | Filter ->
        let matcher =
          if strict then Filter.strict ~unicode input.pattern
          else Filter.fuzzy ~unicode input.pattern
        in
        List.iter
          (fun item ->
            match Filter.run matcher item.label with
            | None -> ()
            | Some { score; spans } ->
              let highlights = if nonempty item.display_label then custom item (Some spans) else spans in
              add ~filtered:true input.source item (float_of_int score +. boost item) highlights)
          data.options)
    inputs;
  match !options with
  | [] -> []
  | first :: _ ->
    let ordered = List.stable_sort (compare_section ~dynamic:!dynamic) (List.rev !section_order) in
    let _, offsets =
      List.fold_left
        (fun (offset, offsets) section ->
          offset -. 100_000., Section_names.add section.name offset offsets)
        (-100_000., Section_names.empty) ordered
    in
    let with_offset option =
      match section_of option.completion with
      | None -> option
      | Some section ->
        { option with score = option.score +. Section_names.find section.name offsets }
    in
    let sorted = Array.make !total first in
    List.iteri (fun i option -> sorted.(!total - i - 1) <- with_offset option) !options;
    Array.stable_sort (fun a b ->
      let by_score = js_difference_order (b.score -. a.score) in
      if by_score <> 0 then by_score else compare_completions a.completion b.completion) sorted;
    deduplicate sorted

let apply_to_range ~view ~insert item ~from ~to_ =
  match item.apply with
  | Custom apply -> apply view item ~from ~to_
  | Insert_text text when Array.length text > 0 -> insert text ~from ~to_ ~picked:item
  | Insert_text _ | Default_label -> insert item.label ~from ~to_ ~picked:item
