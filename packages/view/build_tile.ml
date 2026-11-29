(* Based on CodeMirror view 6.44.2 src/buildtile.ts. Copyright (C) 2018-2021
   by Marijn Haverbeke <marijn@haverbeke.berlin> and others, MIT license. *)

module State = Codemirror_ml_state
module Text = State.Text
module Utf16 = State.Utf16
module Attrs = Map.Make (String)
module Wrapper_cursor = State.Range_set.Cursor

let normalize ~length ranges =
  let rec collect rev = function
    | [] -> List.rev rev
    | (from, to_) :: rest -> (
        if from < 0 || to_ < from || to_ > length then
          invalid_arg "Build_tile: invalid render window";
        match rev with
        | (start, stop) :: tail when from <= stop ->
            collect ((start, max stop to_) :: tail) rest
        | _ -> collect ((from, to_) :: rev) rest)
  in
  collect [] (List.sort compare ranges)

type draft = {
  mutable content : Tile.content;
  from : int;
  mutable to_ : int;
  mutable break_after : bool;
  mutable reverse_children : draft list;
}

let draft content from to_ =
  { content; from; to_; break_after = false; reverse_children = [] }

let append parent child =
  parent.reverse_children <- child :: parent.reverse_children

let rec freeze (node : draft) : Tile.plan =
  let children = List.rev_map freeze node.reverse_children in
  (match (node.content, node.reverse_children) with
  | Tile.Block_wrapper _, last :: _ ->
      node.to_ <- last.to_ + Bool.to_int last.break_after
  | _ -> ());
  {
    content = node.content;
    from = node.from;
    to_ = node.to_;
    break_after = node.break_after;
    children;
  }

type wrapper = {
  from : int;
  to_ : int;
  value : Tile.Block_wrapper.t;
  rank : int;
}

type builder = {
  root : draft;
  wrappers : Tile.Block_wrapper.t Wrapper_cursor.t;
  mutable active_wrappers : wrapper list;
  mutable wrapper_pos : int;
  mutable pos : int;
  mutable line : draft option;
  mutable last_block : draft option;
  mutable after_widget : (draft * Tile.widget) option;
  mutable pending_attrs : string Attrs.t;
  mutable composing_text : draft option;
}

let compare_wrapper a b =
  let rank = Int.compare b.rank a.rank in
  if rank <> 0 then rank else Int.compare b.to_ a.to_

let rec insert_wrapper wrapper = function
  | next :: rest when compare_wrapper next wrapper <= 0 ->
      next :: insert_wrapper wrapper rest
  | rest -> wrapper :: rest

let read_wrappers b =
  if b.pos - b.wrapper_pos > 10_000 then (
    Wrapper_cursor.goto b.wrappers b.pos;
    b.active_wrappers <- []);
  b.wrapper_pos <- b.pos;
  let rec read active =
    match Wrapper_cursor.current b.wrappers with
    | Some range when range.from <= b.pos ->
        let rank = Option.value (Wrapper_cursor.rank b.wrappers) ~default:0 in
        Wrapper_cursor.next b.wrappers;
        if range.to_ < b.pos then read active
        else
          let value = State.Range_value.payload range.value in
          let rank = (rank * 102) + Tile.Block_wrapper.rank value in
          read
            (insert_wrapper
               { from = range.from; to_ = range.to_; rank; value }
               active)
    | _ -> active
  in
  b.active_wrappers <-
    read (List.filter (fun wrap -> wrap.to_ >= b.pos) b.active_wrappers)

let add_block b node =
  read_wrappers b;
  let parent =
    List.fold_left
      (fun parent wrapper ->
        match parent.reverse_children with
        | ({ content = Tile.Block_wrapper previous; _ } as last) :: _
          when wrapper.from < b.pos
               && Tile.Block_wrapper.equal previous wrapper.value ->
            last
        | _ ->
            let wrap = draft (Tile.Block_wrapper wrapper.value) b.pos b.pos in
            append parent wrap;
            wrap)
      b.root b.active_wrappers
  in
  append parent node

let base_attrs = Attrs.singleton "class" "cm-line"

let add_line_attrs b decoration =
  let add attrs (name, value) =
    let value =
      match (name, Attrs.find_opt name attrs) with
      | "class", Some before when before <> "" -> before ^ " " ^ value
      | "style", Some before when before <> "" -> before ^ ";" ^ value
      | _ -> value
    in
    Attrs.add name value attrs
  in
  b.pending_attrs <-
    List.fold_left add b.pending_attrs (Decoration.attributes decoration)

let start_line b =
  let node = draft (Tile.Line (Attrs.bindings b.pending_attrs)) b.pos b.pos in
  add_block b node;
  b.line <- Some node;
  b.last_block <- Some node;
  node

let ensure_line b = match b.line with Some line -> line | None -> start_line b

let placement_after : Tile.widget_placement -> bool = function
  | Point { after } -> after
  | Replacement { inclusive_end; _ } -> inclusive_end

let block_covered b =
  match b.last_block with
  | None -> false
  | Some { break_after = true; _ } -> false
  | Some { content = Tile.Widget widget; _ } -> placement_after widget.placement
  | Some _ -> true

let ensure_uncovered_line b =
  if not (block_covered b) then ignore (start_line b)

let add_buffer parent pos side =
  append parent (draft (Tile.Buffer side) pos pos)

let flush_buffer b =
  match b.after_widget with
  | Some (_, { placement = Tile.Point { after = true }; _ }) -> ()
  | Some (parent, _) ->
      add_buffer parent b.pos `Before;
      b.after_widget <- None
  | None -> ()

let end_line b =
  match b.line with
  | None -> ()
  | Some line ->
      flush_buffer b;
      (match line.reverse_children with
      | { content = Tile.Widget _; _ } :: _ | [] ->
          append line (draft Tile.Break b.pos b.pos)
      | _ when line.from = line.to_ ->
          append line (draft Tile.Break b.pos b.pos)
      | _ -> ());
      b.line <- None;
      b.after_widget <- None

let add_break b =
  ensure_uncovered_line b;
  Option.iter (fun node -> node.break_after <- true) b.last_block;
  end_line b;
  b.pos <- b.pos + 1

let ensure_marks line pos marks open_start =
  let rec descend parent open_start = function
    | [] -> parent
    | mark :: rest -> (
        match parent.reverse_children with
        | ({ content = Tile.Mark previous; _ } as last) :: _
          when open_start > 0 && Decoration.equal previous mark ->
            descend last (open_start - 1) rest
        | _ ->
            let node = draft (Tile.Mark mark) pos pos in
            append parent node;
            descend node 0 rest)
  in
  descend line open_start (List.rev marks)

let extend_marks (line : draft) marks stop =
  line.to_ <- stop;
  let rec extend parent = function
    | [] -> ()
    | _ :: rest -> (
        match parent.reverse_children with
        | child :: _ ->
            child.to_ <- stop;
            extend child rest
        | [] -> assert false)
  in
  extend line marks

let chunk = 512

let add_text b text marks open_start =
  flush_buffer b;
  let line = ensure_line b in
  let parent = ensure_marks line b.pos marks open_start in
  let stop = b.pos + Utf16.length text in
  (match parent.reverse_children with
  | ({ content = Tile.Text before; _ } as prev) :: _
    when Utf16.length before + Utf16.length text < chunk
         &&
         (match b.composing_text with None -> true | Some active -> active != prev)
    ->
      prev.content <- Tile.Text (Utf16.append before text);
      prev.to_ <- stop
  | _ -> append parent (draft (Tile.Text (Utf16.compact text)) b.pos stop));
  extend_marks line marks stop;
  b.pos <- stop;
  b.after_widget <- None

let add_composition b doc ~from ~to_ marks =
  flush_buffer b;
  let line = ensure_line b in
  let parent = ensure_marks line from marks max_int in
  let text = Utf16.compact (Text.slice_string doc ~from ~to_ ()) in
  let node = draft (Tile.Text text) from to_ in
  append parent node;
  extend_marks line marks to_;
  b.pos <- to_;
  b.after_widget <- None;
  b.pending_attrs <- base_attrs;
  b.composing_text <- Some node

let widget_of deco =
  let start_side = Decoration.start_side deco in
  let placement : Tile.widget_placement =
    if Decoration.kind deco = Decoration.Replace then
      Replacement
        {
          inclusive_start = start_side < 0;
          inclusive_end = Decoration.end_side deco > 0;
        }
    else Point { after = start_side > 0 }
  in
  {
    Tile.value = Decoration.widget_of deco;
    block = Decoration.is_block deco;
    placement;
  }

let same_point_side b (widget : Tile.widget) =
  match (widget.placement, b.after_widget) with
  | Point { after }, Some (_, { placement = Point { after = previous }; _ }) ->
      after = previous
  | _ -> false

let add_widget b deco stop marks open_start =
  let widget = widget_of deco in
  let node = draft (Tile.Widget widget) b.pos stop in
  if widget.block then (
    if Decoration.start_side deco > 0 then ensure_uncovered_line b;
    end_line b;
    add_block b node;
    b.last_block <- Some node;
    b.pos <- stop)
  else
    let no_buffer = same_point_side b widget in
    if not no_buffer then flush_buffer b;
    let line = ensure_line b in
    let parent = ensure_marks line b.pos marks open_start in
    (match widget.placement with
    | Point { after = false } -> ()
    | _ when not no_buffer -> add_buffer parent b.pos `After
    | _ -> ());
    append parent node;
    extend_marks line marks stop;
    b.pos <- stop;
    b.after_widget <- Some (parent, widget)

let render_text b doc ~from ~to_ ~marks ~open_start =
  let cursor = Text.iter_range doc ~from ~to_ () in
  let all_open = List.length marks in
  let rec emit_text text open_start offset =
    let len = Utf16.length text in
    if offset < len then (
      let count = min chunk (len - offset) in
      add_text b (Utf16.sub text offset count) marks open_start;
      b.pending_attrs <- base_attrs;
      emit_text text all_open (offset + count))
  in
  let rec render open_start =
    ignore (Text.Cursor.next cursor);
    if not (Text.Cursor.done_ cursor) then (
      if Text.Cursor.line_break cursor then (
        add_break b;
        b.pending_attrs <- base_attrs)
      else emit_text (Text.Cursor.value cursor) open_start 0;
      render all_open)
  in
  render open_start

let window ?(block_wrappers = []) ?(allow_block = fun _ -> true)
    ?(trailing_line = true) ?composition ~doc ~decorations ~from ~to_ () =
  if from < 0 || to_ < from || to_ > Text.length doc then
    invalid_arg "Build_tile.window: invalid render window";
  let root = draft (Tile.Gap 0) from to_ in
  let b =
    {
      root;
      wrappers = State.Range_set.iter_sets ~from block_wrappers;
      active_wrappers = [];
      wrapper_pos = from;
      pos = from;
      line = None;
      last_block = None;
      after_widget = None;
      pending_attrs = base_attrs;
      composing_text = None;
    }
  in
  let final_point = ref false in
  let span ~from ~to_ ~marks ~open_start =
    final_point := false;
    render_text b doc ~from ~to_ ~marks ~open_start
  in
  let point ~from:point_from ~to_:point_to deco ~marks ~open_start ~rank =
    if trailing_line || point_from < to_ then
      match Decoration.kind deco with
      | Decoration.Line -> add_line_attrs b deco
      | Decoration.Widget | Decoration.Replace ->
          if not (allow_block rank) then (
            if Decoration.is_block deco then
              invalid_arg "Block decorations may not be specified via plugins";
            if
              point_to > point_from
              && Text.lines (Text.slice doc ~from:point_from ~to_:point_to ())
                 > 1
            then
              invalid_arg
                "Decorations that replace line breaks may not be specified via \
                 plugins");
          final_point := true;
          (* A replacement crossing the left edge still has a tile in this
           window, independent of any other rendered interval. *)
          add_widget b deco point_to marks (min open_start (List.length marks));
          b.pending_attrs <- base_attrs
      | Decoration.Mark -> assert false
  in
  let span, point =
    match composition with
    | None -> (span, point)
    | Some (start, stop, marks) ->
        (* Use one sweep so boundary points are neither dropped nor rendered
           twice. The live ancestor marks replace the marks inside the span. *)
        let around from to_ open_start emit =
          if to_ <= start || from >= stop then emit from to_ open_start
          else (
            if from < start then emit from start open_start;
            if Option.is_none b.composing_text then (
              add_composition b doc ~from:start ~to_:stop marks;
              final_point := false);
            if to_ > stop then emit stop to_ max_int)
        in
        ( (fun ~from ~to_ ~marks ~open_start ->
            around from to_ open_start (fun from to_ open_start ->
                span ~from ~to_ ~marks ~open_start)),
          fun ~from ~to_ deco ~marks ~open_start ~rank ->
            around from to_ open_start (fun from to_ open_start ->
                point ~from ~to_ deco ~marks ~open_start ~rank) )
  in
  let open_end =
    Decoration.iter_render_spans decorations ~from ~to_ ~span ~point
  in
  let covered_to_end =
    !final_point && open_end > 0
    &&
    match b.last_block with
    | Some { content = Tile.Widget { block = true; _ }; _ } -> true
    | _ -> false
  in
  if trailing_line && not covered_to_end then ensure_uncovered_line b;
  end_line b;
  List.rev_map freeze root.reverse_children

let gap ~from ~to_ : Tile.plan list =
  if from < to_ then
    [
      {
        content = Gap (to_ - from);
        from;
        to_;
        break_after = false;
        children = [];
      };
    ]
  else []

let build ?block_wrappers ?allow_block ~doc ~decorations ~ranges () =
  let length = Text.length doc in
  let ranges = normalize ~length ranges in
  let add_gap from to_ rev = List.rev_append (gap ~from ~to_) rev in
  let rec build_from pos rev = function
    | [] -> List.rev (add_gap pos length rev)
    | (from, to_) :: rest ->
        let rev = add_gap pos from rev in
        let tiles =
          window ?block_wrappers ?allow_block ~doc ~decorations ~from ~to_ ()
        in
        build_from to_ (List.rev_append tiles rev) rest
  in
  build_from 0 [] ranges
