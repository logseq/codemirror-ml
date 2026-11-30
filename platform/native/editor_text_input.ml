module State = Codemirror_ml_state
module Editor = State.Editor_state
module Text = State.Text
module Selection = State.Editor_selection
module Range = State.Selection_range
module Change = State.Change_set
module Transaction = State.Transaction
module View = Codemirror_ml_view.Editor_view
module Composition = Codemirror_ml_view.Input

type t = {
  mutable document : Text.t option;
  mutable revision : Input.revision;
  mutable snapshot : Input.surrounding_text option;
  mutable composition : Composition.t;
  mutable composing_view : View.t option;
  mutable marked : Geometry.range option;
  mutable pending_mark : (Text.t * Geometry.range) option;
}

let create () =
  {
    document = None;
    revision = 0;
    snapshot = None;
    composition = Composition.initial;
    composing_view = None;
    marked = None;
    pending_mark = None;
  }

let writable state =
  Editor.facet state View.editable && not (Editor.read_only state)

let affinity assoc =
  if assoc < 0 then Geometry.Before else if assoc > 0 then After else Neutral

let assoc = function Geometry.Before -> -1 | Neutral -> 0 | After -> 1

let host_selection range : Geometry.selection =
  {
    anchor = Range.anchor range;
    head = Range.head range;
    affinity = affinity (Range.assoc range);
  }

let editor_range (selection : Geometry.selection) =
  Range.range ~anchor:selection.anchor ~assoc:(assoc selection.affinity)
    selection.head

let within length pos = pos >= 0 && pos <= length

let valid_range length (range : Geometry.range) =
  range.from >= 0 && range.from <= range.to_ && range.to_ <= length

let valid_selection length (selection : Geometry.selection) =
  within length selection.anchor && within length selection.head

let window length (selection : Geometry.selection) =
  let limit = min length 4096 in
  let left = min selection.anchor selection.head in
  let right = max selection.anchor selection.head in
  let center_left, center_right =
    if right - left <= limit then (left, right)
    else (selection.head, selection.head)
  in
  let from =
    min (length - limit)
      (max 0 (center_left - ((limit - (center_right - center_left)) / 2)))
  in
  (from, from + limit)

let finish_composition t =
  Option.iter (fun view -> View.set_composing view false) t.composing_view;
  t.composing_view <- None;
  t.composition <- Composition.initial;
  t.marked <- None;
  t.pending_mark <- None

let sync t input state =
  let doc = Editor.doc state in
  (match t.document with
  | Some previous when previous != doc ->
      (* State preserves the immutable document across selection/config updates. *)
      t.revision <- t.revision + 1;
      t.marked <-
        (match t.pending_mark with
        | Some (expected, marked) when expected == doc -> Some marked
        | _ -> None)
  | _ -> ());
  t.document <- Some doc;
  if Option.is_some t.composing_view && not (writable state) then
    finish_composition t;
  (* Keep advertising a revision for native selection in non-writable views. *)
  let selection = host_selection (Selection.main (Editor.selection state)) in
  let from, to_ = window (Text.length doc) selection in
  let previous_window =
    match t.snapshot with
    | Some snapshot when snapshot.revision = t.revision && snapshot.from = from
      ->
        t.snapshot
    | _ -> None
  in
  match previous_window with
  | Some previous
    when previous.selection = selection && previous.marked = t.marked ->
      ()
  | _ ->
      let text =
        match previous_window with
        | Some previous -> previous.text
        | None ->
            (* The default LF preserves document offsets with any line separator. *)
            Text.slice_string doc ~from ~to_ () |> State.Utf16.compact
      in
      let snapshot =
        Some
          {
            Input.revision = t.revision;
            from;
            text;
            selection;
            marked = t.marked;
          }
      in
      t.snapshot <- snapshot;
      input.Input.set_surrounding_text snapshot

let clear t input =
  finish_composition t;
  if Option.is_some t.document then t.revision <- t.revision + 1;
  t.document <- None;
  t.snapshot <- None;
  input.Input.set_surrounding_text None

let current t state revision =
  revision = t.revision
  && Option.exists (fun doc -> doc == Editor.doc state) t.document

let dispatch_selection view state selection =
  let old_selection = Editor.selection state in
  if host_selection (Selection.main old_selection) = selection then true
  else
    let selection =
      Selection.replace_range old_selection (editor_range selection)
    in
    Result.is_ok
      (View.dispatch_specs view
         [ Transaction.spec ~selection ~user_event:"select" () ])

let edit_transaction state ~composition ~inserted ~source (edit : Input.text_edit) =
  let from = edit.replace.from and to_ = edit.replace.to_ in
  let changes =
    Editor.changes state
      (Change.Edit
         { from; to_ = Some to_; insert = Some (Change.Text inserted) })
  in
  if
    not
      (Option.for_all
         (valid_selection (Change.new_length changes))
         edit.selection)
  then None
  else
    let old_selection = Editor.selection state in
    let main = Selection.main old_selection in
    let main_after =
      match edit.selection with
      | Some selection -> Some (editor_range selection)
      | None when from <= Range.from main && to_ >= Range.to_ main ->
          Some (Range.cursor ~assoc:(-1) (from + Text.length inserted))
      | None -> None
    in
    let selection =
      Option.map
        (fun range ->
          Selection.replace_range
            (Selection.map old_selection (Change.desc changes))
            range)
        main_after
    in
    let composition, _ = Composition.reduce composition Record_change in
    (* Direct native composition phases leave no delayed browser edit to time. *)
    let composition, origin =
      Composition.classify_default_insert composition ~now_ms:0.
    in
    let user_event =
      match source with
      | Some `Paste -> "input.paste"
      | Some `Composition -> Composition.user_event Composition.Compose_start
      | _ -> Composition.user_event origin
    in
    let tr =
      lazy
        (Editor.update state
           [
             Transaction.spec ~changes:(Change.Set changes) ?selection
               ~user_event
               ~scroll_into_view:true ();
           ])
    in
    Some (tr, composition)

let dispatch_edit t input view state ~inserted ~source (edit : Input.text_edit) =
  let previous_composition = t.composition in
  match edit_transaction state ~composition:previous_composition ~inserted ~source edit with
  | None -> false
  | Some (tr, _) when source = Some `Typing
      && View.run_input_handlers view
           { replaced = { from_ = edit.replace.from; to_ = edit.replace.to_ }; inserted }
           ~default:(fun () -> Lazy.force tr) ->
      true
  | Some (tr, composition) ->
      let tr = Lazy.force tr in
      let changes = Transaction.changes tr in
      let pending_mark =
        Option.map
          (fun (marked : Geometry.range) ->
            let from = Change.map_pos changes ~assoc:(-1) marked.from in
            let to_ = Change.map_pos changes ~assoc:1 marked.to_ in
            (Transaction.new_doc tr, { Geometry.from; to_ }))
          t.marked
      in
      t.pending_mark <- pending_mark;
      (* A retained host can synchronize from inside dispatch's render. *)
      Fun.protect
        ~finally:(fun () -> t.pending_mark <- None)
        (fun () ->
          match View.dispatch view tr with
          | Error _ -> false
          | Ok () ->
              if not (View.destroyed view) then (
                if t.composition == previous_composition then
                  t.composition <- composition;
                sync t input (View.state view));
              true)

let handle t input view event =
  let state = View.state view in
  let length = Text.length (Editor.doc state) in
  if View.destroyed view then false
  else
    match event with
    | (Input.Text_edit edit | Input.Text_edit_lines (edit, _)) as event
      when current t state edit.revision
           && writable state
           && valid_range length edit.replace ->
        let inserted, source =
          match event with
          | Input.Text_edit_lines (_, source) -> Text.of_string edit.insert, Some source
          | _ -> Editor.to_text state edit.insert, None
        in
        dispatch_edit t input view state ~inserted ~source edit
    | Input.Selection_changed { revision; selection }
      when Option.is_some selection || not (current t state revision) ->
        let handled =
          current t state revision
          && Option.exists
               (fun selection ->
                 valid_selection length selection
                 && dispatch_selection view state selection)
               selection
        in
        if not (View.destroyed view) then (
          let state = View.state view in
          let authoritative =
            Some (host_selection (Selection.main (Editor.selection state)))
          in
          if input.Input.selection () <> authoritative then
            input.set_selection authoritative;
          if handled then sync t input state);
        handled
    | Input.Composition { phase; revision; marked }
      when current t state revision
           && Option.for_all (valid_range length) marked -> (
        match phase with
        | (Start | Update) when writable state ->
            if phase = Start then finish_composition t;
            let composition, _ =
              Composition.begin_or_update t.composition ~state
                ~main_spans_line_blocks:false
            in
            t.composition <- composition;
            t.composing_view <- Some view;
            t.marked <- marked;
            View.set_composing view true;
            sync t input state;
            true
        | End | Cancel_composition ->
            finish_composition t;
            sync t input state;
            true
        | Start | Update -> false)
    | _ -> false
