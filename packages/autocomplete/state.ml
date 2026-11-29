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

module Editor = Codemirror_ml_state
module Editor_view = Codemirror_ml_view.Editor_view
module Overlay = Codemirror_ml_view.Overlay
module Completion_config = Config
module Source_ids = Map.Make (Int)

type editor_active =
  ( Editor.Editor_state.t,
    Editor_view.t,
    Overlay.node,
    Editor.Change_desc.t )
  active

type active_source = { source : editor_source; value : editor_active }

type dialog = {
  id : string;
  anchor : int;
  above : bool;
  options : (int, Editor_view.t, Overlay.node) ranked array;
  completions : editor_completion list;
  selected : int option;
  disabled : bool;
  opened_at : float;
}

type editor_state = {
  id : string;
  active : active_source list;
  by_id : active_source Source_ids.t;
  dialog : dialog option;
  compare_text : (int array -> int array -> int) option;
}

let active_sources state = state.active
let find_source state id = Source_ids.find_opt id state.by_id
let source_id entry = source_id entry.source
let is_pending = function Pending _ -> true | Inactive | Ready _ -> false

let has_pending sources =
  List.exists (fun entry -> is_pending entry.value) sources

let is_active = function Inactive -> false | Pending _ | Ready _ -> true

let has_active state =
  List.exists (fun entry -> is_active entry.value) state.active

let map_position changes assoc pos =
  let assoc = match assoc with Default_association -> -1 | After -> 1 in
  Editor.Change_desc.map_pos changes ~assoc pos

let map_active changes = function
  | Ready ready as value when not (Editor.Change_desc.is_empty changes) -> (
      (match ready.data.map with
        | Some map -> map ready.data changes
        | None -> Some ready.data)
      |> function
      | None -> Inactive
      | Some data ->
          let from, to_ = ready.range in
          let mapped_from = map_position changes Default_association from
          and mapped_to = map_position changes After to_
          and limit = map_position changes Default_association ready.limit in
          if
            data == ready.data && limit = ready.limit && mapped_from = from
            && mapped_to = to_
          then value
          else
            Ready { ready with data; limit; range = (mapped_from, mapped_to) })
  | value -> value

type publication = {
  values : editor_active Source_ids.t;
  time : float;
  compare_text : (int array -> int array -> int) option;
}

let publish_effect =
  Editor.State_effect.define
    ~map:(fun publication changes ->
      Some
        {
          publication with
          values = Source_ids.map (map_active changes) publication.values;
        })
    ()

let publish ?compare_text ~time values =
  let values =
    List.fold_left
      (fun index (id, value) -> Source_ids.add id value index)
      Source_ids.empty values
  in
  Editor.State_effect.of_ publish_effect { values; time; compare_text }

let selected_effect : int Editor.State_effect.key =
  Editor.State_effect.define ()

let set_selected_completion index =
  Editor.State_effect.of_ selected_effect index

type source_effect = Start of activation | Close | Publish of publication

type editor_update = {
  transaction : (Editor.Editor_state.t, Editor.Change_desc.t) transaction;
  effects : source_effect list;
  published_at : float option;
  compare_text : (int array -> int array -> int) option;
}

let interaction (config : Config.t) tr =
  let open Editor in
  let user_event = Transaction.is_user_event tr in
  if
    user_event "input.complete"
    && Option.fold ~none:false ~some:config.activate_on_completion
         (Transaction.annotation tr picked_completion)
  then Reset { activate = true }
  else if user_event "input.type" then
    Typing { activate = config.activate_on_typing }
  else if user_event "delete.backward" then Backspace
  else if Option.is_some (Transaction.selection tr) then
    Reset { activate = false }
  else Other

let editor_update config tr =
  let open Editor in
  let after = Transaction.state tr in
  let changes = Change_set.desc (Transaction.changes tr) in
  let published_at = ref None in
  let compare_text = ref None in
  let effects =
    List.filter_map
      (fun entry ->
        match State_effect.get start_effect entry with
        | Some activation -> Some (Start activation)
        | None when State_effect.is close_effect entry -> Some Close
        | None ->
            Option.map
              (fun publication ->
                published_at := Some publication.time;
                compare_text := publication.compare_text;
                Publish publication)
              (State_effect.get publish_effect entry))
      (Transaction.effects tr)
  in
  {
    transaction =
      {
        state_after = after;
        cursor_before = cursor (Transaction.start_state tr);
        cursor_after = cursor after;
        changes;
        doc_changed = Transaction.doc_changed tr;
        interaction = interaction config tr;
        slice;
        map_pos = map_position changes;
        touches =
          (fun ~from ~to_ ->
            Change_desc.touches_range changes ~from ~to_ () <> Untouched);
      };
    effects;
    published_at = !published_at;
    compare_text = !compare_text;
  }

let update_editor_active update ~id value =
  List.fold_left
    (fun value -> function
      | Start activation -> Pending activation
      | Close -> Inactive
      | Publish { values; _ } ->
          Option.value (Source_ids.find_opt id values) ~default:value)
    (update_active update.transaction value)
    update.effects

let unicode : Filter.unicode =
  let lower text =
    Editor.Utf16.of_code_units text
    |> Codemirror_unicode.Case.to_lowercase |> Editor.Utf16.to_code_units
  in
  let upper text =
    Editor.Utf16.of_code_units text
    |> Codemirror_unicode.Case.to_uppercase |> Editor.Utf16.to_code_units
  in
  { lowercase = lower; uppercase = upper }

let rank_sources ~state ~compare_text (config : Config.t) active =
  let anchor = ref max_int in
  let inputs =
    List.filter_map
      (fun entry ->
        match entry.value with
        | Inactive | Pending _ -> None
        | Ready ready ->
            let from, to_ = ready.range in
            anchor := min from !anchor;
            let pattern =
              match ready.data.filter with
              | Filter -> slice state ~from ~to_
              | Unfiltered -> [||]
            in
            Some { source = source_id entry; result = ready.data; pattern })
      active
  in
  ( !anchor,
    rank ~unicode ~strict:config.filter_strict
      ~compare_completions:(Config.comparator config compare_text) inputs )

let build_dialog ~state ~id ~time ~published ~compare_text (config : Config.t) previous active
    =
  let pending = has_pending active in
  let disable previous =
    if previous.disabled then previous else { previous with disabled = true }
  in
  match previous with
  | Some previous when pending && not published -> Some (disable previous)
  | _ -> (
      let anchor, ranked = rank_sources ~state ~compare_text config active in
      match ranked with
      | [] -> if pending then Option.map disable previous else None
      | _ ->
          let options = Array.of_list ranked in
          let default = if config.select_on_open then Some 0 else None in
          let selected =
            match previous with
            | Some { selected = Some index; options = prior; _ }
              when Some index <> default -> (
                let completion = prior.(index).completion in
                match
                  Array.find_index
                    (fun option -> option.completion == completion)
                    options
                with
                | Some _ as index -> index
                | None -> default)
            | _ -> default
          in
          let completions = List.map (fun option -> option.completion) ranked in
          let opened_at =
            match previous with Some d -> d.opened_at | None -> time
          in
          Some
            {
              id;
              anchor;
              above = config.above_cursor;
              options;
              completions;
              selected;
              disabled = false;
              opened_at;
            })

let dialog_counter = Atomic.make 0

let create_editor_state _ =
  let id = "cm-ac-" ^ string_of_int (Atomic.fetch_and_add dialog_counter 1) in
  { id; active = []; by_id = Source_ids.empty; dialog = None; compare_text = None }

let map_dialog_anchor changes dialog =
  let anchor = map_position changes Default_association dialog.anchor in
  if anchor = dialog.anchor then dialog else { dialog with anchor }

let select_effects effects dialog =
  List.fold_left
    (fun dialog entry ->
      match (dialog, Editor.State_effect.get selected_effect entry) with
      | Some dialog, Some index when index < Array.length dialog.options ->
          let selected = if index < 0 then None else Some index in
          if selected = dialog.selected then Some dialog
          else Some { dialog with selected }
      | _ -> dialog)
    dialog effects

let update_editor_state previous tr =
  let open Editor in
  let state = Transaction.state tr in
  let config = Completion_config.get state in
  let sources =
    match config.override with
    | Some sources -> sources
    | None -> Editor_state.language_data_at state language_data (cursor state)
  in
  let update = editor_update config tr in
  let inherited = if has_active previous then Pending Implicit else Inactive in
  let active =
    List.map
      (fun source ->
        let id = Completion.source_id source in
        let entry =
          match find_source previous id with
          | Some entry -> entry
          | None -> { source; value = inherited }
        in
        let value = update_editor_active update ~id entry.value in
        if value == entry.value then entry else { entry with value })
      sources
  in
  let active =
    if List.equal ( == ) active previous.active then previous.active else active
  in
  let dialog =
    if update.transaction.doc_changed then
      Option.map (map_dialog_anchor update.transaction.changes) previous.dialog
    else previous.dialog
  in
  let published = Option.is_some update.published_at in
  let compare_text = if published then update.compare_text else previous.compare_text in
  let previous_values, values =
    let before = List.map (fun entry -> entry.value) previous.active in
    ( before,
      if active == previous.active then before
      else List.map (fun entry -> entry.value) active )
  in
  let dialog =
    if
      needs_rerank
        ~selection_set:(Option.is_some (Transaction.selection tr))
        ~published ~touches:update.transaction.touches ~previous:previous_values
        ~current:values
    then
      let time =
        match update.published_at with
        | Some time -> time
        | None ->
            Option.value
              (Transaction.annotation tr Transaction.time)
              ~default:0.
      in
      build_dialog ~state ~id:previous.id ~time ~published ~compare_text config dialog active
    else if
      Option.fold ~none:false ~some:(fun dialog -> dialog.disabled) dialog
      && not (has_pending active)
    then None
    else dialog
  in
  let cleared = clear_unmatched ~has_dialog:(Option.is_some dialog) values in
  let active =
    if cleared == values then active
    else
      List.map2
        (fun entry value ->
          if value == entry.value then entry else { entry with value })
        active cleared
  in
  let dialog = select_effects (Transaction.effects tr) dialog in
  if active == previous.active && dialog == previous.dialog
     && Option.equal ( == ) compare_text previous.compare_text then previous
  else
    let by_id =
      if active == previous.active then previous.by_id
      else
        List.fold_left
          (fun index entry -> Source_ids.add (source_id entry) entry index)
          Source_ids.empty active
    in
    { previous with active; by_id; dialog; compare_text }

let attrs state =
  let base = [ ("aria-autocomplete", "list") ] in
  match state.dialog with
  | None -> if state.active = [] then [] else base
  | Some { id; selected; _ } -> (
      let attrs =
        ("aria-haspopup", "listbox") :: ("aria-controls", id) :: base
      in
      match selected with
      | None -> attrs
      | Some index ->
          ("aria-activedescendant", id ^ "-" ^ string_of_int index) :: attrs)

let field =
  Editor.State_field.define ~create:create_editor_state
    ~update:update_editor_state
    ~provide:(fun field ->
      Editor.Facet.from_map Editor_view.content_attributes field (fun state ->
          Editor_view.Static_attributes (attrs state)))
    ()

let get state = Editor.Editor_state.field_opt state field
let dialog state = Option.bind (get state) (fun state -> state.dialog)

let enabled_dialog state =
  match dialog state with
  | Some dialog when not dialog.disabled -> Some dialog
  | _ -> None

let completion_status state =
  match get state with
  | Some field when has_pending field.active -> Some `Pending
  | Some field when has_active field -> Some `Active
  | _ -> None

let current_completions state =
  Option.fold ~none:[]
    ~some:(fun dialog -> dialog.completions)
    (enabled_dialog state)

let selected_completion_index state =
  Option.bind (enabled_dialog state) (fun dialog -> dialog.selected)

let selected_completion state =
  Option.bind (enabled_dialog state) (fun dialog ->
      Option.map
        (fun index -> dialog.options.(index).completion)
        dialog.selected)
