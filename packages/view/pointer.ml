(* Selection and gesture rules adapted from CodeMirror 6 (MIT, copyright
   Marijn Haverbeke and contributors). Upstream view input.ts/cursor.ts at
   8a90c7f7cd110aab365568221c37a3faa12794b8 and state selection.ts at
   651084c8a322b3a19b2bb3e00eee7d4a61d641af. *)

open Codemirror_ml_state

type association = Before | Neutral | After

let assoc_value = function Before -> -1 | Neutral -> 0 | After -> 1

type point = { x : float; y : float }
type hit = { offset : int; assoc : association }
type span = { from_ : int; to_ : int }
type line_bounds = { logical : span; visual : span option; has_break : bool }

type scroll_bounds = {
  left : float;
  top : float;
  right : float;
  bottom : float;
}

type layout = {
  hit_test : point -> hit option;
  line_bounds : hit -> line_bounds option;
  scroll_bounds : scroll_bounds option;
}

type platform = Mac | Other
type button = Primary | Non_primary
type click = Single | Double | Line
type modifiers = { shift : bool; meta : bool; ctrl : bool }

type mouse_down = {
  at : point;
  time_ms : float;
  button : button;
  click : click;
  modifiers : modifiers;
  inside_primary_selection : bool option;
  adds_range_override : bool option;
}

type event =
  | Mouse_down of mouse_down
  | Mouse_move of { at : point; any_button_down : bool }
  | Mouse_up
  | Host_drag_started
  | Cancel
  | Touch_start of { time_ms : float; at : point option }
  | Touch_move
  | Touch_end
  | Touch_cancel
  | Scrolled

type context = {
  state : Editor_state.t;
  focused : bool;
  platform : platform;
  layout : layout;
  adjust_selection : Editor_selection.t -> Editor_selection.t;
}

type effects = {
  transaction : Transaction.t option;
  prevent_default : bool;
  focus_without_scroll : bool;
  record_pointer_origin : bool;
}

let selection_user_event = "select.pointer"

type scroll_delta = { dx : float; dy : float }
type phase = Pending | Selecting | Host_dragging

type selection_style = {
  select : Editor_state.t -> point -> multiple:bool -> Editor_selection.t;
  map : before:Editor_state.t -> after:Editor_state.t -> Change_desc.t -> selection_style;
}

type gesture = {
  phase : phase;
  start_point : point;
  last_point : point;
  start_hit : hit;
  start_selection : Editor_selection.t;
  style : selection_style option;
  click : click;
  extend : bool;
  multiple : bool;
  must_select : bool;
  adjust_selection : Editor_selection.t -> Editor_selection.t;
  scroll : scroll_delta;
}

type t = {
  gesture : gesture option;
  last_touch_time : float option;
  last_touch_point : point option;
  touch_active : bool;
}

let initial =
  {
    gesture = None;
    last_touch_time = None;
    last_touch_point = None;
    touch_active = false;
  }

let gesture_active state = Option.is_some state.gesture
let touch_active state = state.touch_active
let last_touch_point state = state.last_touch_point
let scroll_interval_ms = 50
let zero_scroll = { dx = 0.; dy = 0. }

let scroll_intent state =
  match state.gesture with
  | Some gesture -> gesture.scroll
  | None -> zero_scroll

let no_effects =
  {
    transaction = None;
    prevent_default = false;
    focus_without_scroll = false;
    record_pointer_origin = false;
  }

let group_at state hit =
  let line = Text.line_at (Editor_state.doc state) hit.offset in
  let offset = hit.offset - line.from and length = line.to_ - line.from in
  if length = 0 then Selection_range.cursor hit.offset
  else
    let classify = Editor_state.char_categorizer state hit.offset in
    let cluster_from pos =
      Grapheme.find_cluster_break ~forward:false line.text pos
    and cluster_to pos = Grapheme.find_cluster_break line.text pos in
    let backward = offset = length || (offset > 0 && hit.assoc = Before) in
    let from, to_ =
      if backward then (cluster_from offset, offset)
      else (offset, cluster_to offset)
    in
    let category from to_ = classify (Utf16.sub line.text from (to_ - from)) in
    let selected = category from to_ in
    let rec scan_left from =
      if from = 0 then from
      else
        let prev = cluster_from from in
        if category prev from = selected then scan_left prev else from
    and scan_right to_ =
      if to_ = length then to_
      else
        let next = cluster_to to_ in
        if category to_ next = selected then scan_right next else to_
    in
    Selection_range.undirectional
      ~from:(line.from + scan_left from)
      (line.from + scan_right to_)

let click_range context click hit =
  match click with
  | Single -> Selection_range.cursor ~assoc:(assoc_value hit.assoc) hit.offset
  | Double -> group_at context.state hit
  | Line ->
      let doc = Editor_state.doc context.state in
      let span, logical_end =
        match context.layout.line_bounds hit with
        | Some { logical; visual; has_break } ->
            ( Option.value visual ~default:logical,
              if has_break then Some logical.to_ else None )
        | None ->
            let line = Text.line_bounds_at doc hit.offset in
            ({ from_ = line.from; to_ = line.to_ }, Some line.to_)
      in
      let to_ =
        if span.to_ < Text.length doc && logical_end = Some span.to_ then
          span.to_ + 1
        else span.to_
      in
      Selection_range.undirectional ~from:span.from_ to_

let remove_range_around selection offset =
  let open Selection_range in
  let rec remove index before = function
    | [] -> None
    | r :: after when from r <= offset && offset <= to_ r ->
        let current = Editor_selection.main_index selection in
        let main_index =
          if current = index then 0
          else if current > index then current - 1
          else current
        in
        Some
          (Editor_selection.create ~main_index (List.rev_append before after))
    | r :: after -> remove (index + 1) (r :: before) after
  in
  match Editor_selection.ranges selection with
  | _ :: _ :: _ as ranges -> remove 0 [] ranges
  | _ -> None

let selection_for_hit context gesture hit =
  let open Selection_range in
  let target = click_range context gesture.click hit in
  let base = gesture.start_selection in
  if gesture.extend then
    let range =
      extend
        (Editor_selection.main base)
        ~assoc:(assoc target) ~to_:(to_ target) (from target)
    in
    Editor_selection.replace_range base range
  else
    let candidate =
      if gesture.start_hit.offset = hit.offset then target
      else
        let start = click_range context gesture.click gesture.start_hit in
        let lo = min (from start) (from target)
        and hi = max (to_ start) (to_ target) in
        if lo < from target then range ~assoc:(assoc target) ~anchor:lo hi
        else range ~assoc:(assoc target) ~anchor:hi lo
    in
    if gesture.multiple then
      let removed =
        if gesture.click = Single then remove_range_around base hit.offset
        else None
      in
      match removed with
      | Some selection -> selection
      | None -> Editor_selection.add_range base candidate
    else Editor_selection.create [ candidate ]

let select context gesture selection =
  let candidate = gesture.adjust_selection selection in
  let include_assoc = gesture.phase = Selecting in
  let transaction =
    if
      gesture.must_select
      || not
           (Editor_selection.equal candidate
              (Editor_state.selection context.state)
              ~include_assoc ())
    then
      Some
        (Editor_state.update context.state
           [
             Transaction.spec ~selection:candidate
               ~user_event:selection_user_event ();
           ])
    else None
  in
  ({ gesture with must_select = false }, { no_effects with transaction })

let select_at context gesture =
  match gesture.style with
  | Some style ->
      select context gesture
        (style.select context.state gesture.last_point ~multiple:gesture.multiple)
  | None -> (
      match context.layout.hit_test gesture.last_point with
      | None -> (gesture, no_effects)
      | Some hit -> select context gesture (selection_for_hit context gesture hit))

let distance a b = max (abs_float (a.x -. b.x)) (abs_float (a.y -. b.y))

let scroll_for_point bounds point =
  let speed outside = 8. +. (0.7 *. max 0. outside) in
  let axis position lo hi =
    if position <= lo +. 6. then -.speed (lo -. position)
    else if position >= hi -. 6. then speed (position -. hi)
    else 0.
  in
  match bounds with
  | None -> zero_scroll
  | Some { left; top; right; bottom } ->
      { dx = axis point.x left right; dy = axis point.y top bottom }

let map_gesture ~before ~after changes gesture =
  let start_selection = Editor_selection.map gesture.start_selection changes in
  let start_hit =
    {
      gesture.start_hit with
      (* The hit side is for selection behavior. The initial position maps
         with the default association, as in basicMouseSelection. *)
      offset = Change_desc.map_pos changes gesture.start_hit.offset;
    }
  in
  let style = Option.map (fun style -> style.map ~before ~after changes) gesture.style in
  { gesture with start_hit; start_selection; style }

let apply_transactions state transactions =
  match state.gesture with
  | None -> state
  | Some _
    when List.exists
           (fun tr -> Transaction.is_user_event tr "input.type")
           transactions ->
      { state with gesture = None }
  | Some gesture -> (
      let append changes tr =
        if not (Transaction.doc_changed tr) then changes
        else
          let next = Change_set.desc (Transaction.changes tr) in
          match changes with
          | None -> Some next
          | Some changes -> Some (Change_desc.compose changes next)
      in
      match (transactions, List.fold_left append None transactions) with
      | first :: rest, Some changes ->
          let before = Transaction.start_state first in
          let after = Transaction.state (List.fold_left (fun _ tr -> tr) first rest) in
          { state with gesture = Some (map_gesture ~before ~after changes gesture) }
      | _ -> state)

let pointer_origin = { no_effects with record_pointer_origin = true }

let mouse_down context state style (down : mouse_down) =
  let recent_touch =
    match state.last_touch_time with
    | None -> false
    | Some time -> time > down.time_ms -. 2000.
  in
  if recent_touch then (state, no_effects)
  else if down.button = Non_primary then (state, pointer_origin)
  else
    match context.layout.hit_test down.at with
    | None -> (state, pointer_origin)
    | Some start_hit ->
        let selection = Editor_state.selection context.state in
        let default_adds =
          if context.platform = Mac then down.modifiers.meta
          else down.modifiers.ctrl
        in
        let adds_range =
          Option.value down.adds_range_override ~default:default_adds
        in
        let draggable =
          down.click = Single
          && (not (Selection_range.is_empty (Editor_selection.main selection)))
          && Option.value down.inside_primary_selection ~default:true
        in
        let phase = if draggable then Pending else Selecting in
        let gesture =
          {
            phase;
            start_point = down.at;
            last_point = down.at;
            start_hit;
            start_selection = selection;
            style;
            click = down.click;
            extend = down.modifiers.shift;
            multiple =
              adds_range
              && Editor_state.facet context.state
                   Editor_state.allow_multiple_selections;
            must_select = not context.focused;
            adjust_selection = context.adjust_selection;
            scroll = zero_scroll;
          }
        in
        let gesture, effects =
          if draggable then (gesture, no_effects)
          else
            match style with
            | Some style ->
                select context gesture
                  (style.select context.state down.at ~multiple:gesture.multiple)
            | None -> select context gesture (selection_for_hit context gesture start_hit)
        in
        let effects =
          {
            effects with
            prevent_default = not draggable;
            focus_without_scroll = not context.focused;
          }
        in
        ({ state with gesture = Some gesture }, effects)

let step ?style context state event =
  let stop = { state with gesture = None } in
  match (event, state.gesture) with
  | Mouse_down down, _ -> mouse_down context state style down
  | Touch_start { time_ms; at }, _ ->
      let last_touch_point =
        if Option.is_some at then at else state.last_touch_point
      in
      ( {
          state with
          last_touch_time = Some time_ms;
          last_touch_point;
          touch_active = true;
        },
        pointer_origin )
  | Touch_move, _ -> (state, pointer_origin)
  | (Touch_end | Touch_cancel), _ ->
      ({ state with touch_active = false }, no_effects)
  | (Cancel | Mouse_move { any_button_down = false; _ }), _ -> (stop, no_effects)
  | Mouse_move { at; any_button_down = true }, Some gesture
    when gesture.phase = Selecting
         || (gesture.phase = Pending && distance gesture.start_point at >= 10.)
    ->
      let scroll = scroll_for_point context.layout.scroll_bounds at in
      let gesture, effects =
        select_at context { gesture with last_point = at; scroll }
      in
      ({ state with gesture = Some gesture }, effects)
  | Mouse_up, Some { phase = Host_dragging; _ } -> (stop, no_effects)
  | Mouse_up, Some gesture ->
      let effects =
        if gesture.phase = Pending then snd (select_at context gesture)
        else no_effects
      in
      (stop, { effects with prevent_default = true })
  | Host_drag_started, Some gesture ->
      ( { state with gesture = Some { gesture with phase = Host_dragging } },
        no_effects )
  | Scrolled, Some ({ phase = Selecting; scroll = { dx; dy }; _ } as gesture)
    when dx <> 0. || dy <> 0. ->
      let gesture, effects = select_at context gesture in
      ({ state with gesture = Some gesture }, effects)
  | _ -> (state, no_effects)
