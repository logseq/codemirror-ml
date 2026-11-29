(* Adapted from CodeMirror view's domchange.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license.
   https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8 *)

module State = Codemirror_ml_state
module Text = State.Text
module Utf16 = State.Utf16
module Range = State.Selection_range
module Selection = State.Editor_selection
module Editor = State.Editor_state
module Transaction = State.Transaction
module Change = State.Change_set

type text = Utf16.t
type bounds = Input.bounds = { from_ : int; to_ : int }
type range = Range.t
type edit = { replaced : bounds; inserted : Text.t }
type preference = Start | End
type difference = { from_ : int; old_to : int; new_to : int }

type document = {
  length : int;
  slice : from_:int -> to_:int -> text;
  line_at : int -> bounds;
  line_separator : Utf16.t option;
}

type range_edit = { edit : edit; selection_after : range option }
(** A missing selection means map the original range through the change. An
    explicit selection is expressed in coordinates after this range's edit. *)

type edit_plan =
  | Ignore_read_only
  | Single of range_edit
  | Atomic_insert of { edit : edit; cursor_after : int }
  | Replace_selection of Text.t
  | Change_by_range of range_edit option array

let of_code_units = Utf16.of_code_units
let to_code_units = Utf16.to_code_units
let lf = Utf16.of_utf8 "\n"
let line_break_placeholder = Utf16.of_code_units [| 0xffff |]

let find_diff ~old_text ~new_text ~preferred_pos preference =
  let old_length = Utf16.length old_text
  and new_length = Utf16.length new_text in
  let common_length = min old_length new_length in
  let from_ = ref 0 in
  while
    !from_ < common_length
    && Utf16.get old_text !from_ = Utf16.get new_text !from_
  do
    incr from_
  done;
  if !from_ = common_length && old_length = new_length then None
  else
    let old_to = ref old_length and new_to = ref new_length in
    while
      !old_to > 0 && !new_to > 0
      && Utf16.get old_text (!old_to - 1) = Utf16.get new_text (!new_to - 1)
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

let bounds range = { from_ = Range.from range; to_ = Range.to_ range }

let detect_edit ?(line_separator = lf) ~region_start ~old_text ~new_text ~main
    ~type_over preference =
  let main_bounds = bounds main in
  let selection_from = main_bounds.from_ - region_start
  and selection_to = main_bounds.to_ - region_start in
  let old_length = Utf16.length old_text
  and new_length = Utf16.length new_text in
  let suffix_length = old_length - selection_to in
  let new_selection_end = new_length - suffix_length in
  let inserted from length =
    Text.of_string ~line_separator (Utf16.sub new_text from length)
  in
  let rec matches_at old_start new_start length =
    length = 0
    || Utf16.get old_text old_start = Utf16.get new_text new_start
       && matches_at (old_start + 1) (new_start + 1) (length - 1)
  in
  if
    selection_from < selection_to
    && selection_from >= 0 && selection_to <= old_length
    && selection_from <= new_length
    && new_selection_end >= 0
    && matches_at 0 0 selection_from
    && matches_at selection_to new_selection_end suffix_length
    && (type_over || not (Utf16.equal old_text new_text))
  then
    Some
      {
        replaced = main_bounds;
        inserted =
          inserted selection_from (max 0 (new_selection_end - selection_from));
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
          inserted = inserted diff.from_ (diff.new_to - diff.from_);
        })
      (find_diff ~old_text ~new_text ~preferred_pos preference)

let detect_state_edit state ~from ~to_ ~new_text ~type_over preference =
  if Editor.read_only state then None
  else
    let old_text =
      Text.slice_string (Editor.doc state) ~from ~to_
        ~line_separator:line_break_placeholder ()
    in
    detect_edit ~line_separator:line_break_placeholder ~region_start:from
      ~old_text ~new_text
      ~main:(Selection.main (Editor.selection state))
      ~type_over preference

let plan_edit t ~document ~read_only ~ranges ~main_index ~new_main
    ~composition_span_after ~atomic_boundary edit =
  if read_only then Ignore_read_only
  else
    let main = ranges.(main_index) in
    let main_bounds = bounds main in
    let { from_; to_ } = edit.replaced in
    let replaced_length = to_ - from_
    and main_length = main_bounds.to_ - main_bounds.from_ in
    let insert_length = Text.length edit.inserted in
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
           ~some:(fun selection ->
             Range.is_empty selection && Range.from selection = cursor_after)
           new_main
      && not (Input.started t)
    then
      let prefix = document.slice ~from_:main_bounds.from_ ~to_:from_ in
      let suffix = document.slice ~from_:to_ ~to_:main_bounds.to_ in
      let line_separator = Option.value document.line_separator ~default:lf in
      let inserted = Text.slice_string edit.inserted ~line_separator () in
      Replace_selection
        (Text.of_string ?line_separator:document.line_separator
           (Utf16.concat [ prefix; inserted; suffix ]))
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
          | Some span when Option.is_some new_main ->
              { span with to_ = span.to_ - delta }
          | _ -> document.line_at (Range.head main)
        in
        let for_range index range =
          if index = main_index then Some main_plan
          else
            let b = bounds range in
            let to_ = b.to_ - relative_end in
            let from_ = to_ - Utf16.length replaced in
            if
              from_ < 0 || to_ > document.length
              || (to_ >= protected.from_ && from_ <= protected.to_)
              || not (Utf16.equal (document.slice ~from_ ~to_) replaced)
            then None
            else
              let offset = b.to_ - main_bounds.to_ in
              let shift pos = max 0 (pos + offset) in
              let selection_after =
                Option.map
                  (fun r ->
                    Range.range
                      ~anchor:(shift (Range.anchor r))
                      (shift (Range.head r)))
                  main_after
              in
              Some
                {
                  edit = { edit with replaced = { from_; to_ } };
                  selection_after;
                }
        in
        Change_by_range (Array.mapi for_range ranges)

let document_of_state state =
  let doc = Editor.doc state in
  {
    length = Text.length doc;
    slice = (fun ~from_ ~to_ -> Editor.slice_doc state ~from:from_ ~to_ ());
    line_at =
      (fun pos ->
        let ({ from = from_; to_; _ } : Text.line_bounds) =
          Text.line_bounds_at doc pos
        in
        { from_; to_ });
    line_separator = Editor.facet state Editor.line_separator;
  }

let change_spec { replaced = { from_; to_ }; inserted } =
  Change.Edit
    { from = from_; to_ = Some to_; insert = Some (Change.Text inserted) }

let replace_selection state selection text =
  (* Normalized ranges are ordered and disjoint, so both the edits and their
     post-edit cursors can be assembled in one pass. *)
  let length = Text.length text in
  let rec collect previous_end delta edits cursors = function
    | [] ->
        let changes = Change.Specs (List.rev edits) in
        let selection =
          Selection.create
            ~main_index:(Selection.main_index selection)
            (List.rev cursors)
        in
        Transaction.spec ~changes ~selection ()
    | range :: rest ->
        let from_ = Range.from range and to_ = Range.to_ range in
        if from_ < previous_end then
          Editor.replace_selection state (Change.Text text)
        else
          let edit =
            change_spec { replaced = { from_; to_ }; inserted = text }
          in
          let cursor = Range.cursor ~assoc:(-1) (from_ + length + delta) in
          collect to_
            (delta + length - (to_ - from_))
            (edit :: edits) (cursor :: cursors) rest
  in
  collect 0 0 [] [] (Selection.ranges selection)

let shift_range delta range =
  if delta = 0 then range
  else if Range.is_undirectional range then
    Range.undirectional
      ~from:(Range.from range + delta)
      (Range.to_ range + delta)
  else
    Range.range
      ~anchor:(Range.anchor range + delta)
      ~assoc:(Range.assoc range) ?bidi_level:(Range.bidi_level range)
      ?goal_column:(Range.goal_column range)
      (Range.head range + delta)

let compose_ranges state selection proposals =
  let local range = function
    | None -> (None, range)
    | Some { edit; selection_after } ->
        let spec = change_spec edit in
        let range =
          match selection_after with
          | Some range -> range
          | None -> Range.map range (Change.desc (Editor.changes state spec))
        in
        (Some (edit, spec), range)
  in
  let ranges = Selection.ranges selection in
  (* A guarded linear path for independent edits. The endpoints of a
     replacement translate with the surrounding text. At an insertion point,
     associations can put a selection on either side of the inserted text.
     Delegate interacting edits to State's composition. *)
  let rec independent index delta blocked_through previous_range_end edits
      mapped = function
    | [] ->
        let changes = Change.Specs (List.rev edits) in
        let selection =
          Selection.create
            ~main_index:(Selection.main_index selection)
            (List.rev mapped)
        in
        Some (Transaction.spec ~changes ~selection ())
    | range :: rest -> (
        let edit, after = local range proposals.(index) in
        if
          Range.from after <= blocked_through
          || Range.from after > Range.to_ after
        then None
        else
          let next after_delta edit_end range_end edits =
            independent (index + 1) (delta + after_delta) edit_end range_end
              edits
              (shift_range delta after :: mapped)
              rest
          in
          match edit with
          | None ->
              next 0 blocked_through
                (max previous_range_end (Range.to_ after))
                edits
          | Some ({ replaced = { from_; to_ }; inserted }, spec) ->
              let is_insertion = from_ = to_ in
              if
                from_ <= blocked_through || from_ < previous_range_end
                || (is_insertion && from_ = previous_range_end)
              then None
              else
                let delta = Text.length inserted - (to_ - from_) in
                let blocked_through = if is_insertion then to_ else to_ - 1 in
                next delta blocked_through
                  (Range.to_ after - delta)
                  (spec :: edits))
  in
  match independent 0 0 (-1) (-1) [] [] ranges with
  | Some spec -> spec
  | None ->
      let index = ref 0 in
      Editor.change_by_range state (fun range ->
          let edit, range = local range proposals.(!index) in
          incr index;
          { Editor.range; changes = Option.map snd edit; effects = [] })

let apply_edit ?(handle = fun _ ~default:_ -> false) ?(update_input = ignore) t
    ~state ~now_ms ~new_main ~composition_span_after ~atomic_boundary edit =
  if Editor.read_only state then (t, None)
  else
    let input = ref (fst (Input.reduce t Input.Record_change)) in
    update_input !input;
    let default =
      lazy
        (let selection = Editor.selection state in
         let document = document_of_state state in
         let ranges = Array.of_list (Selection.ranges selection) in
         let spec =
           match
             plan_edit !input ~document ~read_only:false ~ranges
               ~main_index:(Selection.main_index selection)
               ~new_main ~composition_span_after ~atomic_boundary edit
           with
           | Ignore_read_only -> assert false
           | Single { edit; selection_after } ->
               let changes = change_spec edit in
               let selection =
                 Option.map (Selection.replace_range selection) selection_after
               in
               Transaction.spec ~changes ?selection ()
           | Atomic_insert { edit; cursor_after } ->
               let changes = change_spec edit in
               let selection =
                 Selection.create [ Range.cursor ~assoc:(-1) cursor_after ]
               in
               Transaction.spec ~changes ~selection ()
           | Replace_selection text -> replace_selection state selection text
           | Change_by_range proposals ->
               compose_ranges state selection proposals
         in
         let next, origin = Input.classify_default_insert !input ~now_ms in
         input := next;
         update_input next;
         Editor.update state
           [
             spec;
             Transaction.spec ~user_event:(Input.user_event origin)
               ~scroll_into_view:true ();
           ])
    in
    let transaction =
      if handle edit ~default:(fun () -> Lazy.force default) then None
      else Some (Lazy.force default)
    in
    (!input, transaction)

type selection_origin = Keyboard | Pointer

let selection_transaction ?(skip_pointer_atoms = Fun.id) state ~has_focus
    ~editable ~recent_origin selection =
  let old_main = Selection.main (Editor.selection state) in
  let new_main = Selection.main selection in
  if
    (editable && not has_focus)
    || Range.anchor old_main = Range.anchor new_main
       && Range.head old_main = Range.head new_main
  then None
  else
    let selection, user_event, scroll_into_view =
      match recent_origin with
      | None -> (selection, "select", false)
      | Some Keyboard -> (selection, "select", true)
      | Some Pointer -> (skip_pointer_atoms selection, "select.pointer", false)
    in
    Some
      (Editor.update state
         [ Transaction.spec ~selection ~user_event ~scroll_into_view () ])
