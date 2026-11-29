(* Adapted from CodeMirror view's domchange.ts.
   Copyright (C) 2018-2026 by Marijn Haverbeke and others. MIT license.
   https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8 *)

type text = int array
type bounds = Input.bounds = { from_ : int; to_ : int }
type range = Input.range = { anchor : int; head : int }
type edit = { replaced : bounds; inserted : text }
type preference = Start | End
type difference = { from_ : int; old_to : int; new_to : int }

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
    invalid_arg "Domchange.of_code_units";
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

let detect_edit ~region_start ~old_text ~new_text ~main ~type_over preference =
  let main_bounds = bounds main in
  let selection_from = main_bounds.from_ - region_start
  and selection_to = main_bounds.to_ - region_start in
  let old_length = Array.length old_text
  and new_length = Array.length new_text in
  let suffix_length = old_length - selection_to in
  let new_selection_end = new_length - suffix_length in
  let rec matches_at old_start new_start length =
    length = 0
    || old_text.(old_start) = new_text.(new_start)
       && matches_at (old_start + 1) (new_start + 1) (length - 1)
  in
  if
    selection_from < selection_to
    && selection_from >= 0 && selection_to <= old_length
    && selection_from <= new_length
    && new_selection_end >= 0
    && (type_over || old_text <> new_text)
    && matches_at 0 0 selection_from
    && matches_at selection_to new_selection_end suffix_length
  then
    Some
      {
        replaced = main_bounds;
        inserted =
          Array.sub new_text selection_from
            (max 0 (new_selection_end - selection_from));
      }
  else
    let preferred_pos =
      match preference with Start -> selection_from | End -> selection_to
    in
    Option.map
      (fun diff ->
        {
          replaced =
            {
              from_ = region_start + diff.from_;
              to_ = region_start + diff.old_to;
            };
          inserted = Array.sub new_text diff.from_ (diff.new_to - diff.from_);
        })
      (find_diff ~old_text ~new_text ~preferred_pos preference)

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
      && not (Input.started t)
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
      let relative_end = main_bounds.to_ - to_ in
      if
        Array.length ranges < 2
        || (not (Input.started t || Input.has_pending_change t))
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
