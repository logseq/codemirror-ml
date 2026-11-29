(* Adapted from CodeMirror view's input.ts, domchange.ts and domobserver.ts.
   Copyright (C) 2018-2026 by Marijn Haverbeke and others. MIT license.
   https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8 *)

type text = int array
type bounds = { from_ : int; to_ : int }
type range = { anchor : int; head : int }
type edit = { replaced : bounds; inserted : text }
type preference = Start | End
type difference = { from_ : int; old_to : int; new_to : int }
type phase = Idle | Active of { changed : bool; first : bool }
type ending = { at_ms : float; pending_key : bool; pending_change : bool }
type t = { phase : phase; ending : ending option }

let initial = { phase = Idle; ending = None }

type flush_timing = Microtask | Next_frame

type directive =
  | Delete_selection of bounds list
  | Flush_changes of flush_timing
  | Refresh_composition_view of { delay_ms : int }

type event =
  | Begin_or_update of {
      read_only : bool;
      selection : range list;
      main_spans_line_blocks : bool;
    }
  | End_observed of {
      now_ms : float;
      pending_changes : bool;
      android_chrome : bool;
    }
  | End_direct
  | Abandon
  | Record_change

type key_route = Dispatch | Ignore_for_composition
type origin = Type | Compose_start | Compose

type document = {
  length : int;
  slice : from_:int -> to_:int -> text;
  line_at : int -> bounds;
}

type range_edit = { edit : edit; selection_after : range option }
(** A missing selection means map the original range through the change. An
    explicit selection is expressed in coordinates after this range's edit. *)

type edit_plan =
  | Ignore_read_only
  | Single of range_edit
  | Atomic_insert of { edit : edit; cursor_after : int }
  | Replace_selection of text
  | Change_by_range of range_edit option array

let of_code_units units =
  if Array.exists (fun unit -> unit < 0 || unit > 0xffff) units then
    invalid_arg "Composition.of_code_units";
  Array.copy units

let to_code_units = Array.copy

let find_diff ~old_text ~new_text ~preferred_pos preference =
  let old_length = Array.length old_text
  and new_length = Array.length new_text in
  let common_length = min old_length new_length in
  let from_ = ref 0 in
  while !from_ < common_length && old_text.(!from_) = new_text.(!from_) do
    incr from_
  done;
  if !from_ = common_length && old_length = new_length then None
  else
    let old_to = ref old_length and new_to = ref new_length in
    while
      !old_to > 0 && !new_to > 0
      && old_text.(!old_to - 1) = new_text.(!new_to - 1)
    do
      decr old_to;
      decr new_to
    done;
    let from_ = !from_ and old_to = !old_to and new_to = !new_to in
    let preferred_pos =
      match preference with
      | Start -> preferred_pos
      | End ->
          let overlap = max 0 (from_ - min old_to new_to) in
          preferred_pos - (old_to + overlap - from_)
    in
    let align suffix =
      if preferred_pos >= suffix && preferred_pos <= from_ then preferred_pos
      else from_
    in
    let diff =
      if old_to < from_ && old_length < new_length then
        let from_ = align old_to in
        { from_; old_to = from_; new_to = from_ + (new_to - old_to) }
      else if new_to < from_ then
        let from_ = align new_to in
        { from_; old_to = from_ + (old_to - new_to); new_to = from_ }
      else { from_; old_to; new_to }
    in
    Some diff

let bounds { anchor; head } = { from_ = min anchor head; to_ = max anchor head }
let cursor pos = { anchor = pos; head = pos }
let started t = match t.phase with Idle -> false | Active _ -> true
let composing t = match t.phase with Idle -> false | Active a -> a.changed

let reduce t event =
  match event with
  | Begin_or_update { read_only; selection; main_spans_line_blocks } ->
      if started t then (t, [])
      else
        let directives =
          if read_only || not main_spans_line_blocks then []
          else
            let deletions =
              List.filter_map
                (fun range ->
                  if range.anchor = range.head then None
                  else Some (bounds range))
                selection
            in
            if deletions = [] then [] else [ Delete_selection deletions ]
        in
        ({ t with phase = Active { changed = false; first = true } }, directives)
  | End_observed { now_ms; pending_changes; android_chrome } ->
      let ending =
        Some
          {
            at_ms = now_ms;
            pending_key = true;
            pending_change = pending_changes;
          }
      in
      let directive =
        if android_chrome then Flush_changes Next_frame
        else if pending_changes then Flush_changes Microtask
        else Refresh_composition_view { delay_ms = 50 }
      in
      ({ phase = Idle; ending }, [ directive ])
  | End_direct -> ({ t with phase = Idle }, [])
  | Abandon -> (initial, [])
  | Record_change ->
      let phase =
        match t.phase with
        | Idle -> Idle
        | Active active -> Active { active with changed = true }
      in
      ({ t with phase }, [])

let route_key t ~now_ms ~safari_desktop ~synthetic =
  if synthetic then (t, Dispatch)
  else if composing t then (t, Ignore_for_composition)
  else
    match t.ending with
    | Some ending
      when safari_desktop && ending.pending_key && now_ms -. ending.at_ms < 100.
      ->
        ( { t with ending = Some { ending with pending_key = false } },
          Ignore_for_composition )
    | _ -> (t, Dispatch)

let user_event = function
  | Type -> "input.type"
  | Compose -> "input.type.compose"
  | Compose_start -> "input.type.compose.start"

let classify_default_insert t ~now_ms =
  let recent_end =
    match t.ending with
    | Some ending -> ending.pending_change && now_ms -. ending.at_ms < 50.
    | None -> false
  in
  if not (composing t || recent_end) then (t, Type)
  else
    let ending =
      Option.map (fun ending -> { ending with pending_change = false }) t.ending
    in
    match t.phase with
    | Active active when active.first ->
        ({ ending; phase = Active { active with first = false } }, Compose_start)
    | phase -> ({ ending; phase }, Compose)

let plan_edit t ~document ~read_only ~ranges ~main_index ~new_main
    ~composition_span_after ~atomic_boundary edit =
  if read_only then Ignore_read_only
  else
    let main = ranges.(main_index) in
    let main_bounds = bounds main in
    let { from_; to_ } = edit.replaced in
    let replaced_length = to_ - from_
    and main_length = main_bounds.to_ - main_bounds.from_ in
    let insert_length = Array.length edit.inserted in
    let cursor_after = from_ + insert_length in
    let out_of_selection =
      (from_ = to_ && from_ < main_bounds.from_) || from_ > main_bounds.to_
    in
    if out_of_selection && atomic_boundary = Some from_ then
      Atomic_insert { edit; cursor_after }
    else if
      from_ >= main_bounds.from_ && to_ <= main_bounds.to_
      && replaced_length >= (main_length + 2) / 3
      && Option.fold ~none:true
           ~some:(fun selection -> selection = cursor cursor_after)
           new_main
      && not (started t)
    then
      let prefix = document.slice ~from_:main_bounds.from_ ~to_:from_ in
      let suffix = document.slice ~from_:to_ ~to_:main_bounds.to_ in
      Replace_selection (Array.concat [ prefix; edit.inserted; suffix ])
    else
      let delta = insert_length - replaced_length in
      let new_length = document.length + delta in
      let main_after =
        match new_main with
        | Some range ->
            let b = bounds range in
            if b.from_ >= 0 && b.to_ <= new_length then new_main else None
        | None -> None
      in
      let main_plan = { edit; selection_after = main_after } in
      let pending_change =
        Option.fold ~none:false
          ~some:(fun ending -> ending.pending_change)
          t.ending
      in
      let relative_end = main_bounds.to_ - to_ in
      if
        Array.length ranges < 2
        || (not (started t || pending_change))
        || abs relative_end > 10
      then Single main_plan
      else
        let replaced = document.slice ~from_ ~to_ in
        let protected =
          match composition_span_after with
          | Some span -> { span with to_ = span.to_ - delta }
          | None -> document.line_at main.head
        in
        let for_range index range =
          if index = main_index then Some main_plan
          else
            let b = bounds range in
            let to_ = b.to_ - relative_end in
            let from_ = to_ - replaced_length in
            if
              from_ < 0 || to_ > document.length
              || (to_ >= protected.from_ && from_ <= protected.to_)
              || document.slice ~from_ ~to_ <> replaced
            then None
            else
              let offset = b.to_ - main_bounds.to_ in
              let shift pos = max 0 (pos + offset) in
              let selection_after =
                Option.map
                  (fun r -> { anchor = shift r.anchor; head = shift r.head })
                  main_after
              in
              Some
                {
                  edit = { edit with replaced = { from_; to_ } };
                  selection_after;
                }
        in
        Change_by_range (Array.mapi for_range ranges)
