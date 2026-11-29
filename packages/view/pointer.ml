(* Selection and gesture rules adapted from CodeMirror 6 (MIT, copyright
   Marijn Haverbeke and contributors). Upstream view input.ts/cursor.ts at
   8a90c7f7cd110aab365568221c37a3faa12794b8 and state selection.ts at
   651084c8a322b3a19b2bb3e00eee7d4a61d641af. *)

type association = Before | Neutral | After

type range = {
  anchor : int;
  head : int;
  assoc : association;
  undirectional : bool;
  bidi_level : int option;
  goal_column : float option;
}

let range ?(assoc = Neutral) anchor head =
  let assoc =
    match assoc with
    | Neutral when head < anchor -> After
    | Neutral when head > anchor -> Before
    | assoc -> assoc
  in
  {
    anchor;
    head;
    assoc;
    undirectional = false;
    bidi_level = None;
    goal_column = None;
  }

type selection = { ranges : range list; main_index : int }
type selection_error = Empty_selection | Invalid_main_index

let from r = min r.anchor r.head
let to_ r = max r.anchor r.head
let empty r = r.anchor = r.head

let rec ordered_and_disjoint = function
  | left :: (right :: _ as rest) ->
      let end_ = to_ left and start = from right in
      (end_ < start || (end_ = start && not (empty right)))
      && ordered_and_disjoint rest
  | [] | [ _ ] -> true

let sort_and_merge ~main_index ranges =
  let marked =
    List.mapi (fun index range -> (range, index = main_index)) ranges
  in
  let by_start (left, _) (right, _) = Int.compare (from left) (from right) in
  let merge acc ((next, next_main) as marked_range) =
    match acc with
    | (prev, prev_main) :: rest
      when from next < to_ prev || (empty next && from next = to_ prev) ->
        let lo = from prev and hi = max (to_ prev) (to_ next) in
        let joined =
          if next.anchor > next.head then range hi lo else range lo hi
        in
        (joined, prev_main || next_main) :: rest
    | _ -> marked_range :: acc
  in
  let merged =
    List.rev (List.fold_left merge [] (List.stable_sort by_start marked))
  in
  let main_index = Option.get (List.find_index snd merged) in
  { ranges = List.map fst merged; main_index }

let normalize ~main_index ranges =
  if ordered_and_disjoint ranges then { ranges; main_index }
  else sort_and_merge ~main_index ranges

let make_selection ~main_index ranges =
  match ranges with
  | [] -> Error Empty_selection
  | _ when main_index < 0 || main_index >= List.length ranges ->
      Error Invalid_main_index
  | _ -> Ok (normalize ~main_index ranges)

let single range = { ranges = [ range ]; main_index = 0 }
let main selection = List.nth selection.ranges selection.main_index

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
  word_bounds : hit -> span option;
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
  | Document_changed of (assoc:association -> int -> int)
  | Scrolled

type context = {
  selection : selection;
  focused : bool;
  allow_multiple : bool;
  platform : platform;
  layout : layout;
  adjust_selection : selection -> selection;
}

type effects = {
  selection : selection option;
  prevent_default : bool;
  focus_without_scroll : bool;
  record_pointer_origin : bool;
}

let selection_user_event = "select.pointer"

type scroll_delta = { dx : float; dy : float }
type phase = Pending | Selecting | Host_dragging

type gesture = {
  phase : phase;
  start_point : point;
  last_point : point;
  start_hit : hit;
  start_selection : selection;
  click : click;
  extend : bool;
  multiple : bool;
  must_select : bool;
  adjust_selection : selection -> selection;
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
    selection = None;
    prevent_default = false;
    focus_without_scroll = false;
    record_pointer_origin = false;
  }

let undirectional span =
  { (range span.from_ span.to_) with undirectional = true; assoc = Neutral }

let click_range layout click hit =
  let cursor = range ~assoc:hit.assoc hit.offset hit.offset in
  match click with
  | Single -> cursor
  | Double -> (
      match layout.word_bounds hit with
      | Some span -> undirectional span
      | None -> range hit.offset hit.offset)
  | Line -> (
      match layout.line_bounds hit with
      | None -> cursor
      | Some { logical; visual; has_break } ->
          let span = Option.value visual ~default:logical in
          let to_ =
            if has_break && span.to_ = logical.to_ then span.to_ + 1
            else span.to_
          in
          undirectional { span with to_ })

let remove_range_around selection offset =
  let rec remove index before = function
    | [] -> None
    | r :: after when from r <= offset && offset <= to_ r ->
        let current = selection.main_index in
        let main_index =
          if current = index then 0
          else if current > index then current - 1
          else current
        in
        Some { ranges = List.rev_append before after; main_index }
    | r :: after -> remove (index + 1) (r :: before) after
  in
  match selection.ranges with
  | _ :: _ :: _ -> remove 0 [] selection.ranges
  | _ -> None

let extend_range original target =
  let anchor = original.anchor and lo = from target and hi = to_ target in
  if lo <= anchor && anchor <= hi then range ~assoc:target.assoc lo hi
  else
    let head = if abs (lo - anchor) > abs (hi - anchor) then lo else hi in
    range ~assoc:target.assoc anchor head

let selection_for_hit layout gesture hit =
  let target = click_range layout gesture.click hit in
  let base = gesture.start_selection in
  if gesture.extend then
    let main_index = base.main_index in
    let ranges =
      List.mapi
        (fun index original ->
          if index = main_index then extend_range original target else original)
        base.ranges
    in
    normalize ~main_index ranges
  else
    let candidate =
      if gesture.start_hit.offset = hit.offset then target
      else
        let start = click_range layout gesture.click gesture.start_hit in
        let lo = min (from start) (from target)
        and hi = max (to_ start) (to_ target) in
        if lo < from target then range ~assoc:target.assoc lo hi
        else range ~assoc:target.assoc hi lo
    in
    if gesture.multiple then
      let removed =
        if gesture.click = Single then remove_range_around base hit.offset
        else None
      in
      match removed with
      | Some selection -> selection
      | None -> normalize ~main_index:0 (candidate :: base.ranges)
    else single candidate

let equal_selection ~include_assoc left right =
  let rec equal_ranges left right =
    match (left, right) with
    | [], [] -> true
    | a :: rest_a, b :: rest_b ->
        a.anchor = b.anchor && a.head = b.head
        && a.goal_column = b.goal_column
        && ((not include_assoc) || (not (empty a)) || a.assoc = b.assoc)
        && equal_ranges rest_a rest_b
    | _ -> false
  in
  left.main_index = right.main_index && equal_ranges left.ranges right.ranges

let select context gesture hit =
  let candidate =
    gesture.adjust_selection (selection_for_hit context.layout gesture hit)
  in
  let include_assoc = gesture.phase = Selecting in
  let selection =
    if
      gesture.must_select
      || not (equal_selection ~include_assoc candidate context.selection)
    then Some candidate
    else None
  in
  ({ gesture with must_select = false }, { no_effects with selection })

let select_at context gesture =
  match context.layout.hit_test gesture.last_point with
  | None -> (gesture, no_effects)
  | Some hit -> select context gesture hit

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

let map_range map r =
  if empty r then
    let offset = map ~assoc:Before r.anchor in
    { r with anchor = offset; head = offset }
  else
    let lo = map ~assoc:After (from r) and hi = map ~assoc:Before (to_ r) in
    if r.anchor < r.head then { r with anchor = lo; head = hi }
    else { r with anchor = hi; head = lo }

let map_gesture map gesture =
  let base = gesture.start_selection in
  let start_selection =
    normalize ~main_index:base.main_index (List.map (map_range map) base.ranges)
  in
  let start_hit =
    {
      gesture.start_hit with
      offset = map ~assoc:Before gesture.start_hit.offset;
    }
  in
  { gesture with start_hit; start_selection }

let pointer_origin = { no_effects with record_pointer_origin = true }

let mouse_down context state (down : mouse_down) =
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
        let default_adds =
          if context.platform = Mac then down.modifiers.meta
          else down.modifiers.ctrl
        in
        let adds_range =
          Option.value down.adds_range_override ~default:default_adds
        in
        let draggable =
          down.click = Single
          && (not (empty (main context.selection)))
          && Option.value down.inside_primary_selection ~default:true
        in
        let phase = if draggable then Pending else Selecting in
        let gesture =
          {
            phase;
            start_point = down.at;
            last_point = down.at;
            start_hit;
            start_selection = context.selection;
            click = down.click;
            extend = down.modifiers.shift;
            multiple = context.allow_multiple && adds_range;
            must_select = not context.focused;
            adjust_selection = context.adjust_selection;
            scroll = zero_scroll;
          }
        in
        let gesture, effects =
          if draggable then (gesture, no_effects)
          else select context gesture start_hit
        in
        let effects =
          {
            effects with
            prevent_default = not draggable;
            focus_without_scroll = not context.focused;
          }
        in
        ({ state with gesture = Some gesture }, effects)

let step context state event =
  let stop = { state with gesture = None } in
  match (event, state.gesture) with
  | Mouse_down down, _ -> mouse_down context state down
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
  | Document_changed map, Some gesture ->
      ({ state with gesture = Some (map_gesture map gesture) }, no_effects)
  | Scrolled, Some ({ phase = Selecting; scroll = { dx; dy }; _ } as gesture)
    when dx <> 0. || dy <> 0. ->
      let gesture, effects = select_at context gesture in
      ({ state with gesture = Some gesture }, effects)
  | _ -> (state, no_effects)
