(* Based on CodeMirror view 6.44.2 src/tile.ts. Copyright (C) 2018-2021
   by Marijn Haverbeke <marijn@haverbeke.berlin> and others, MIT license. *)

module State = Codemirror_ml_state
module Attributes = Map.Make (String)

type attributes = (string * string) list

module Block_wrapper = struct
  type t = { tag_name : string; attributes : attributes; rank : int }
  type range = t State.Range.t
  type set = t State.Range_set.t

  let create ?(attributes = []) ?(rank = 50) ~tag_name () =
    let attributes =
      List.fold_left
        (fun attrs (name, value) -> Attributes.add name value attrs)
        Attributes.empty attributes
      |> Attributes.bindings
    in
    { tag_name; attributes; rank = max 0 (min 100 rank) }

  let tag_name t = t.tag_name
  let attributes t = t.attributes
  let rank t = t.rank

  let equal a b =
    a == b || (String.equal a.tag_name b.tag_name && a.attributes = b.attributes)

  let kind = State.Range_value.create_kind ~equal

  let range value ~from ?(to_ = from) () =
    if from < 0 || to_ < from then invalid_arg "Tile.Block_wrapper.range";
    let value =
      State.Range_value.create ~kind ~start_side:(-1) ~end_side:(-1) value
    in
    State.Range.create ~from ~to_ value

  let set = State.Range_set.of_ranges
end

type widget_placement =
  | Point of { after : bool }
  | Replacement of { inclusive_start : bool; inclusive_end : bool }

type widget = {
  value : Decoration.Widget.t option;
  block : bool;
  placement : widget_placement;
}

type content =
  | Line of attributes
  | Mark of Decoration.t
  | Text of State.Utf16.t
  | Widget of widget
  | Buffer of [ `Before | `After ]
  | Break
  | Block_wrapper of Block_wrapper.t
  | Gap of int

type plan = {
  content : content;
  from : int;
  to_ : int;
  break_after : bool;
  children : plan list;
}

type 'node t = {
  content : content;
  from : int;
  to_ : int;
  break_after : bool;
  handle : 'node;
  children : 'node t list;
}

let content t = t.content
let from t = t.from
let to_ t = t.to_
let break_after t = t.break_after
let handle t = t.handle
let children t = t.children

module Internal = struct
  let mount (plan : plan) ~handle ~children =
    {
      content = plan.content;
      from = plan.from;
      to_ = plan.to_;
      break_after = plan.break_after;
      handle;
      children;
    }

  let content_equal a b =
    a == b
    ||
    match (a, b) with
    | Line a, Line b -> a = b
    | Mark a, Mark b -> Decoration.equal a b
    | Text a, Text b -> State.Utf16.equal a b
    | Widget a, Widget b ->
        a.block = b.block && a.placement = b.placement
        && Option.equal Decoration.Widget.equal a.value b.value
    | Block_wrapper a, Block_wrapper b -> Block_wrapper.equal a b
    | Gap a, Gap b -> a = b
    | Break, Break -> true
    | Buffer a, Buffer b -> a = b
    | _ -> false

  let category = function
    | Line _ -> 0
    | Mark _ -> 1
    | Text _ -> 2
    | Widget { block = false; _ } -> 3
    | Widget { block = true; _ } -> 4
    | Buffer _ -> 5
    | Break -> 6
    | Block_wrapper _ -> 7
    | Gap _ -> 8
end
