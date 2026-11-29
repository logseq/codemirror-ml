(* Based on EditContextManager in domobserver.ts in @codemirror/view.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Range = State.Selection_range
module Text = State.Text
module Update = View.View_update

type enable = Android | Always | Disabled

type pending = {
  edit : View.Domchange.edit;
  browser_from : int;
  browser_inserted_length : int;
  previous : unit -> Utf16.t;
  can_acknowledge : bool;
  crosses_window : bool;
}

type composition = {
  context_base : int;
  mutable editor_base : int;
  mutable drifted_text : Utf16.t option;
}

type t = {
  content : Dom.element;
  context : Edit_context.t;
  get_state : unit -> State.Editor_state.t;
  apply_edit : View.Domchange.edit -> Range.t option -> unit;
  apply_selection : State.Editor_selection.t -> unit;
  composition_start : unit -> unit;
  composition_end : unit -> unit;
  set_formatting : (View.Decoration.set -> unit) option;
  char_rect : int -> Geometry.rect option;
  selection_rect : unit -> Geometry.rect option;
  double_space_workaround : bool;
  mutable subscription : Edit_context.subscription option;
  mutable attached : bool;
  mutable from : int;
  mutable to_ : int;
  mutable context_length : int;
  mutable pending : pending option;
  mutable composing : bool;
  mutable composition : composition option;
}

let margin = 10_000
let min_margin = 500
let max_size = 3 * margin
let lf = State.Utf16.of_utf8 "\n"
let clamp lower upper pos = max lower (min upper pos)

let main state =
  State.Editor_selection.main (State.Editor_state.selection state)

let doc = State.Editor_state.doc
let active t = t.attached

let to_browser text =
  match Utf16.of_code_units (State.Utf16.to_code_units text) with
  | Ok text -> text
  | Error _ -> assert false

let to_shared text = State.Utf16.of_code_units (Utf16.to_code_units text)
let slice doc ~from ~to_ = to_browser (Text.slice_string doc ~from ~to_ ())

let window state =
  let head = Range.head (main state) and length = Text.length (doc state) in
  (max 0 (head - margin), head + min margin (length - head))

let offset t =
  match t.composition with
  | Some c when Option.is_some c.drifted_text -> c.editor_base - c.context_base
  | _ -> t.from

let editor_pos t ~context_length ~doc_length pos =
  clamp 0 doc_length (offset t + clamp 0 context_length pos)

let set_selection t state =
  let range = main state and base = offset t in
  let position pos = clamp 0 t.context_length (pos - base) in
  let anchor = position (Range.anchor range)
  and head = position (Range.head range) in
  if Edit_context.selection t.context <> (anchor, head) then
    Edit_context.update_selection t.context ~anchor ~head

let replace_text t ~from ~to_ text =
  Edit_context.update_text t.context ~from ~to_ text;
  t.context_length <- t.context_length + Utf16.length text - (to_ - from)

let reset_window t state =
  let from, to_ = window state in
  let text = slice (doc state) ~from ~to_ in
  t.from <- from;
  t.to_ <- to_;
  t.pending <- None;
  if Edit_context.text t.context <> text then
    replace_text t ~from:0 ~to_:t.context_length text;
  set_selection t state

let set_editable t editable =
  if editable <> t.attached then (
    t.attached <- editable;
    if editable then Edit_context.attach t.content t.context
    else Edit_context.detach t.content t.context)

let end_composition t =
  if t.composing then (
    t.composing <- false;
    let drifted =
      Option.fold t.composition ~none:false ~some:(fun c ->
          Option.is_some c.drifted_text)
    in
    t.composition <- None;
    if drifted then reset_window t (t.get_state ());
    t.composition_end ())

let start_composition t =
  if active t && not t.composing then (
    t.composing <- true;
    t.composition_start ())

let revert_pending t =
  match t.pending with
  | None -> ()
  | Some pending ->
      t.pending <- None;
      replace_text t ~from:pending.browser_from
        ~to_:(pending.browser_from + pending.browser_inserted_length)
        (pending.previous ())

let range_valid t state =
  let head = Range.head (main state) in
  head >= t.from && head <= t.to_
  && (t.from = 0 || head - t.from >= min_margin)
  && (t.to_ = Text.length (doc state) || t.to_ - head >= min_margin)
  && t.to_ - t.from <= max_size

let matches pending from to_ inserted =
  let bounds = pending.edit.replaced in
  bounds.from_ = from && bounds.to_ = to_
  && Text.equal pending.edit.inserted inserted

let acknowledge t changes =
  match t.pending with
  | Some pending when pending.can_acknowledge ->
      let found = ref false in
      State.Change_set.iter_changes changes (fun from to_ _ _ insert ->
          if matches pending from to_ insert then found := true);
      if !found then (
        t.pending <- None;
        Some pending)
      else None
  | _ -> None

let apply_changes t changes pending =
  let valid = ref true in
  let doc_length = State.Change_set.length changes in
  State.Change_set.iter_changes changes (fun from_a to_a from_b _ inserted ->
      if !valid then
        let removed = to_a - from_a in
        let to_b = from_b + removed in
        let added = Text.length inserted in
        let delta = added - removed in
        if
          Option.fold pending ~none:false ~some:(fun pending ->
              matches pending from_a to_a inserted)
        then t.to_ <- t.to_ + delta
        else if to_b < t.from || (to_b = t.from && (from_b < to_b || t.from > 0))
        then (
          t.from <- t.from + delta;
          t.to_ <- t.to_ + delta)
        else if from_b < t.to_ || (from_b = t.to_ && from_a = doc_length) then
          if
            from_b < t.from || to_b > t.to_ || t.to_ - t.from + delta > max_size
          then valid := false
          else (
            replace_text t ~from:(from_b - t.from) ~to_:(to_b - t.from)
              (to_browser (Text.to_string inserted));
            t.to_ <- t.to_ + delta));
  !valid

let touches changes from to_ =
  State.Change_set.touches_range changes ~from ~to_ ()
  <> State.Change_desc.Untouched

let drift t update changes =
  match t.composition with
  | None -> false
  | Some c ->
      let before = main (Update.start_state update) in
      if
        Option.is_none c.drifted_text
        && (not (touches changes (Range.from before) (Range.to_ before)))
        && List.exists
             (fun transaction ->
               (not (State.Transaction.is_user_event transaction "input.type"))
               && touches (State.Transaction.changes transaction) t.from t.to_)
             (Update.transactions update)
      then c.drifted_text <- Some (Edit_context.text t.context);
      c.editor_base <-
        State.Change_set.map_pos changes ~assoc:(-1) c.editor_base;
      Option.is_some c.drifted_text

let sync t ~editable update =
  if Option.is_some t.subscription then (
    let state = Update.state update in
    let changes = Update.changes update in
    let pending = acknowledge t changes in
    let had_pending = Option.is_some pending || Option.is_some t.pending in
    revert_pending t;
    if (not editable) && active t then (
      set_editable t false;
      end_composition t;
      reset_window t state)
    else if drift t update changes then ()
    else if
      Option.fold pending ~none:false ~some:(fun p -> p.crosses_window)
      || (not (apply_changes t changes pending))
      || not (range_valid t state)
    then reset_window t state
    else if
      Update.doc_changed update || Update.selection_set update || had_pending
    then set_selection t state;
    set_editable t editable)

(* A selected range may reach past the context window. The shared diff only
   compares as many units at each edge as the insertion contains. Represent the
   unread middle by one unit and restore its length in the resulting offsets. *)
let find_diff doc ~from ~to_ ~insert ~preferred_pos preference =
  let old_length = to_ - from and new_length = State.Utf16.length insert in
  let elide =
    old_length > max_size && old_length - new_length - new_length > 1
  in
  if not elide then
    View.Domchange.find_diff
      ~old_text:(Text.slice_string doc ~from ~to_ ())
      ~new_text:insert ~preferred_pos preference
  else
    let removed = old_length - (2 * new_length) - 1 in
    let old_text =
      State.Utf16.concat
        [
          Text.slice_string doc ~from ~to_:(from + new_length) ();
          lf;
          Text.slice_string doc ~from:(to_ - new_length) ~to_ ();
        ]
    in
    let preferred_pos =
      match preference with
      | View.Domchange.Start -> preferred_pos
      | End -> preferred_pos - removed
    in
    Option.map
      (fun (diff : View.Domchange.difference) ->
        { diff with old_to = diff.old_to + removed })
      (View.Domchange.find_diff ~old_text ~new_text:insert ~preferred_pos
         preference)

external attribute : Dom.element -> string -> Js.String.t option
  = "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]

let auto_period = Js.Re.fromString {|^\. ?$|}
let composition_word = Js.Re.fromString {|[\\p{Alphabetic}\\p{Number}_]|}

let on_text_update t (event : Edit_context.text_update) =
  if
    active t && event.from >= 0 && event.to_ >= event.from
    && event.to_ <= t.context_length
  then (
    let state = t.get_state () in
    let doc = doc state and range = main state in
    let doc_length = Text.length doc
    and old_context_length = t.context_length in
    let map = editor_pos t ~context_length:old_context_length ~doc_length in
    let raw_from = map event.from and raw_to = map event.to_ in
    if t.composing && Option.is_none t.composition then
      t.composition <-
        Some
          {
            context_base = event.from;
            editor_base = raw_from;
            drifted_text = None;
          };
    let browser_inserted_length = Utf16.length event.text in
    t.context_length <-
      old_context_length + browser_inserted_length - (event.to_ - event.from);
    let anchor = Range.anchor range and head = Range.head range in
    let from, to_ =
      if raw_from = t.from && anchor < t.from then (anchor, raw_to)
      else if raw_to = t.to_ && anchor > t.to_ then (raw_from, anchor)
      else (raw_from, raw_to)
    in
    let preference, preferred_pos =
      if raw_to - raw_from > browser_inserted_length then
        (View.Domchange.End, Range.from range - from)
      else (View.Domchange.Start, Range.to_ range - from)
    in
    let inserted = to_shared event.text in
    let selection doc_length =
      let base = offset t - (raw_from - from) in
      let map pos = clamp 0 doc_length (base + clamp 0 t.context_length pos) in
      (map event.anchor, map event.head)
    in
    match
      find_diff doc ~from ~to_ ~insert:inserted ~preferred_pos preference
    with
    | None ->
        let new_anchor, new_head = selection doc_length in
        if new_anchor <> anchor || new_head <> head then (
          t.apply_selection
            (State.Editor_selection.single ~head:new_head new_anchor);
          set_selection t (t.get_state ()))
    | Some diff ->
        let autocorrect =
          t.double_space_workaround
          && from + diff.from_ = head - 1
          && Js.Re.test ~str:(Utf16.to_js_string event.text) auto_period
          && attribute t.content "autocorrect" = Some "off"
        in
        let edit : View.Domchange.edit =
          if autocorrect then
            {
              replaced = { from_ = from; to_ };
              inserted =
                Text.of_lines
                  [
                    State.Utf16.of_utf8
                      (if browser_inserted_length = 1 then " " else "  ");
                  ];
            }
          else
            {
              replaced = { from_ = from + diff.from_; to_ = from + diff.old_to };
              inserted =
                Text.of_string ~line_separator:lf
                  (State.Utf16.sub inserted diff.from_ (diff.new_to - diff.from_));
            }
        in
        let replaced = edit.replaced
        and insert_length = Text.length edit.inserted in
        let new_length =
          doc_length + insert_length - (replaced.to_ - replaced.from_)
        in
        let anchor, head = selection new_length in
        let browser_before =
          Option.bind t.composition (fun c -> c.drifted_text)
        in
        let previous () =
          match browser_before with
          | Some browser_before ->
              Utf16.sub browser_before event.from (event.to_ - event.from)
          | None -> slice doc ~from:raw_from ~to_:raw_to
        in
        t.pending <-
          Some
            {
              edit;
              browser_from = event.from;
              browser_inserted_length;
              previous;
              can_acknowledge = not autocorrect;
              crosses_window = from <> raw_from || to_ <> raw_to;
            };
        let finish () =
          if Option.is_some t.pending then (
            revert_pending t;
            set_selection t (t.get_state ()));
          Option.iter
            (fun composition ->
              if Option.is_some composition.drifted_text then
                composition.drifted_text <- Some (Edit_context.text t.context))
            t.composition
        in
        (match
           if not (State.Editor_state.read_only state) then
             t.apply_edit edit (Some (Range.range ~anchor head))
         with
        | () -> finish ()
        | exception error ->
            finish ();
            raise error);
        if t.composing && replaced.from_ < replaced.to_ && insert_length = 0
        then
          let left = clamp 0 t.context_length (event.from - 1)
          and right = clamp 0 t.context_length (event.from + 1) in
          let around =
            Utf16.sub (Edit_context.text t.context) left (right - left)
          in
          if not (Js.Re.test ~str:(Utf16.to_js_string around) composition_word)
          then end_composition t)

let on_character_bounds t ~from ~to_ =
  if active t then
    let start = clamp 0 t.context_length from in
    let stop = clamp start t.context_length to_ in
    let base = offset t and doc_length = Text.length (doc (t.get_state ())) in
    let previous = ref None in
    let empty = lazy (Geometry.rect ~x:0. ~y:0. ~width:0. ~height:0.) in
    let rects =
      Array.init (stop - start) (fun index ->
          let pos = base + start + index in
          (if pos >= 0 && pos < doc_length then
             match t.char_rect pos with
             | Some _ as rect -> previous := rect
             | None -> ());
          match !previous with Some rect -> rect | None -> Lazy.force empty)
    in
    Edit_context.update_character_bounds t.context ~from:start rects

let no_underline = Js.Re.fromStringWithFlags "none" ~flags:"i"
let thin_underline = Js.Re.fromStringWithFlags "thin" ~flags:"i"
let lowercase_start = Js.Re.fromString "^[a-z]"

let on_format_update t formats =
  if active t then
    Option.iter
      (fun apply ->
        let doc_length = Text.length (doc (t.get_state ())) in
        let map = editor_pos t ~context_length:t.context_length ~doc_length in
        let make format ranges =
          let style = Edit_context.underline_style format
          and thickness = Edit_context.underline_thickness format in
          let from, to_ = Edit_context.format_range format in
          let from, to_ = (map from, map to_) in
          if
            from >= to_
            || Js.Re.test ~str:style no_underline
            || Js.Re.test ~str:thickness no_underline
          then ranges
          else
            let line =
              match style with
              | "Dashed" -> "dashed "
              | "Squiggle" -> "wavy "
              | style when Js.Re.test ~str:style lowercase_start -> style ^ " "
              | _ -> ""
            in
            let width =
              if Js.Re.test ~str:thickness thin_underline then "1px" else "2px"
            in
            let style = "text-decoration: underline " ^ line ^ width in
            let mark =
              View.Decoration.mark ~attributes:[ ("style", style) ] ()
            in
            View.Decoration.range mark ~from ~to_ :: ranges
        in
        apply (View.Decoration.set (Array.fold_right make formats [])))
      t.set_formatting

let measure t =
  if active t then (
    Edit_context.update_control_bounds t.context
      (Geometry.element_box t.content);
    Option.iter
      (Edit_context.update_selection_bounds t.context)
      (t.selection_rect ()))

let handle_beforeinput t ~pos_from_dom event =
  if active t && Input.input_type event = "insertReplacementText" then
    match (Input.input_transfer event, Input.target_ranges event) with
    | Some transfer, ranges when Array.length ranges > 0 -> (
        let text = Input.get_data transfer ~mime:"text/plain" in
        let first = ranges.(0) and state = t.get_state () in
        match (pos_from_dom first.start, pos_from_dom first.end_) with
        | Some from_, Some to_
          when Utf16.length text > 0
               && from_ >= 0 && from_ <= to_
               && to_ <= Text.length (doc state) ->
            let inserted = State.Editor_state.to_text state (to_shared text) in
            if not (State.Editor_state.read_only state) then
              t.apply_edit { replaced = { from_; to_ }; inserted } None;
            true
        | _ -> false)
    | _ -> false
  else false

let create ?(enable = Android) ~content ~get_state ~editable ~apply_edit
    ~apply_selection ~composition_start ~composition_end ?set_formatting
    ~char_rect ~selection_rect () =
  if
    enable = Disabled
    || not
         (Editor_mobile.supports_edit_context content
            ~android_only:(enable = Android))
  then None
  else
    let state = get_state () in
    let from, to_ = window state and main = main state in
    let text = slice (doc state) ~from ~to_ in
    let anchor = clamp from to_ (Range.anchor main) - from
    and head = Range.head main - from in
    Option.map
      (fun context ->
        let t =
          {
            content;
            context;
            get_state;
            apply_edit;
            apply_selection;
            composition_start;
            composition_end;
            set_formatting;
            char_rect;
            selection_rect;
            double_space_workaround = Editor_mobile.mac_or_android content;
            subscription = None;
            attached = false;
            from;
            to_;
            context_length = to_ - from;
            pending = None;
            composing = false;
            composition = None;
          }
        in
        let subscription =
          Edit_context.listen context
            {
              text_update = on_text_update t;
              format_update = on_format_update t;
              character_bounds_update = on_character_bounds t;
              composition_start = (fun () -> start_composition t);
              composition_end = (fun () -> if active t then end_composition t);
            }
        in
        t.subscription <- Some subscription;
        set_editable t editable;
        t)
      (Edit_context.create content ~text ~anchor ~head)

let reset t ~editable =
  if Option.is_some t.subscription then (
    set_editable t false;
    end_composition t;
    reset_window t (t.get_state ());
    set_editable t editable)

let detach t =
  Option.iter Edit_context.remove t.subscription;
  t.subscription <- None;
  t.pending <- None;
  t.composing <- false;
  t.composition <- None;
  set_editable t false
