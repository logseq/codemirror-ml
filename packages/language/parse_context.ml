(* Based on @codemirror/language src/language.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Lezer_common
module State = Codemirror_ml_state

type readiness = ((unit, exn) result -> unit) -> unit

type t = {
  parser : Parser.t;
  state : State.Editor_state.t;
  clock_ms : unit -> float;
  doc_length : int;
  mutable fragments : Fragment.t list;
  mutable tree : Tree.t;
  mutable tree_length : int;
  mutable viewport : Range.t;
  mutable skipped : Range.t list;
  mutable parse : Partial_parse.t option;
  mutable temp_skipped : Range.t list;
  mutable readiness : readiness list;
}

let create ?(clock_ms = Language_clock.now_ms) parser state ~viewport =
  {
    parser;
    state;
    clock_ms;
    doc_length = State.Text.length (State.Editor_state.doc state);
    fragments = [];
    tree = Tree.empty;
    tree_length = 0;
    viewport;
    skipped = [];
    parse = None;
    temp_skipped = [];
    readiness = [];
  }

let state t = t.state
let tree t = t.tree
let tree_length t = t.tree_length
let fragments t = t.fragments
let viewport t = t.viewport
let current_key = Domain.DLS.new_key (fun () -> None)
let current () = Domain.DLS.get current_key

let with_context t f =
  let previous = current () in
  Domain.DLS.set current_key (Some t);
  Fun.protect f ~finally:(fun () -> Domain.DLS.set current_key previous)

let start_parse t =
  Parser.start_parse ~fragments:t.fragments t.parser
    (Doc_input.create (State.Editor_state.doc t.state))

let cut_fragments fragments (range : Range.t) =
  Fragment.apply_changes fragments
    [
      {
        from_a = range.from;
        to_a = range.to_;
        from_b = range.from;
        to_b = range.to_;
      };
    ]

let save_tree t tree ~length ~partial =
  t.fragments <-
    List.fold_left cut_fragments
      (Fragment.add_tree ~fragments:t.fragments ~partial tree)
      t.temp_skipped;
  t.temp_skipped <- [];
  t.tree_length <- length;
  t.tree <- tree;
  t.parse <- None

let is_done t upto =
  let upto = min upto t.doc_length in
  t.tree_length >= upto
  &&
  match t.fragments with
  | first :: _ -> first.from = 0 && first.to_ >= upto
  | [] -> false

let stop_at parse pos =
  match Partial_parse.stopped_at parse with
  | Some previous when previous <= pos -> ()
  | _ -> Partial_parse.stop_at parse pos

let take_tree t =
  match t.parse with
  | Some parse ->
      let pos = Partial_parse.parsed_pos parse in
      if pos >= t.tree_length then (
        stop_at parse pos;
        let rec finish () =
          match Partial_parse.advance parse with
          | Partial_parse.More -> finish ()
          | Partial_parse.Done tree -> tree
        in
        let tree = with_context t finish in
        save_tree t tree ~length:pos ~partial:true)
  | None -> ()

let work_with ?upto t ~make_stop =
  let target = Option.fold ~none:t.doc_length ~some:(min t.doc_length) upto in
  if t.tree != Tree.empty && is_done t target then (
    take_tree t;
    true)
  else
    with_context t (fun () ->
        let stop = make_stop () in
        let start () =
          let parse = start_parse t in
          t.parse <- Some parse;
          parse
        in
        let rec advance parse =
          match Partial_parse.advance parse with
          | Partial_parse.More -> if stop () then false else advance parse
          | Partial_parse.Done tree ->
              let stopped_at = Partial_parse.stopped_at parse in
              let length = Option.value ~default:t.doc_length stopped_at in
              save_tree t tree ~length ~partial:(Option.is_some stopped_at);
              if length >= target then true
              else
                let next = start () in
                if stop () then false else advance next
        in
        let parse =
          match t.parse with Some parse -> parse | None -> start ()
        in
        if target < t.doc_length then stop_at parse target;
        advance parse)

let work ?upto t ~stop = work_with ?upto t ~make_stop:(fun () -> stop)

let work_for ?upto t ~timeout_ms =
  work_with ?upto t ~make_stop:(fun () ->
      let deadline = t.clock_ms () +. timeout_ms in
      fun () -> t.clock_ms () > deadline)

let changes t changes state =
  let module Change = State.Change_desc in
  let fragments = t.fragments
  and tree = t.tree
  and tree_length = t.tree_length in
  take_tree t;
  let next = create ~clock_ms:t.clock_ms t.parser state ~viewport:t.viewport in
  next.readiness <- t.readiness;
  (if Change.is_empty changes then (
     next.fragments <- fragments;
     next.tree <- tree;
     next.tree_length <- tree_length;
     next.skipped <- t.skipped)
   else
     let changed_ranges = ref [] in
     Change.iter_changed_ranges changes (fun from_a to_a from_b to_b ->
         changed_ranges :=
           { Fragment.from_a; to_a; from_b; to_b } :: !changed_ranges);
     next.fragments <-
       Fragment.apply_changes fragments (List.rev !changed_ranges);
     next.viewport <-
       Range.make
         ~from:(Change.map_pos changes ~assoc:(-1) t.viewport.from)
         ~to_:(Change.map_pos changes ~assoc:1 t.viewport.to_);
     next.skipped <-
       List.filter_map
         (fun (range : Range.t) ->
           let from = Change.map_pos changes ~assoc:1 range.from in
           let to_ = Change.map_pos changes ~assoc:(-1) range.to_ in
           if from < to_ then Some (Range.make ~from ~to_) else None)
         t.skipped);
  next

let reset t =
  take_tree t;
  t.parse <- None

let update_viewport t (viewport : Range.t) =
  if t.viewport = viewport then false
  else (
    t.viewport <- viewport;
    let touched = ref false in
    let keep skipped (range : Range.t) =
      if range.from < viewport.to_ && range.to_ > viewport.from then (
        t.fragments <- cut_fragments t.fragments range;
        touched := true;
        skipped)
      else range :: skipped
    in
    (match t.skipped with
    | [] -> ()
    | skipped -> t.skipped <- List.fold_left keep [] (List.rev skipped));
    if !touched then reset t;
    !touched)

let skip_until_in_view t range = t.skipped <- range :: t.skipped

let skipping_parser ?until () =
  Parser.create (fun _ _ ranges ->
      let from, to_ =
        match ranges with
        | (first : Range.t) :: rest ->
            ( first.from,
              List.fold_left
                (fun _ (range : Range.t) -> range.to_)
                first.to_ rest )
        | [] -> (0, 0)
      in
      let pos = ref from in
      Partial_parse.create
        ~parsed_pos:(fun () -> !pos)
        ~stop_at:(fun _ -> ())
        ~advance:(fun () ->
          (match current () with
          | Some t ->
              t.temp_skipped <- List.rev_append ranges t.temp_skipped;
              Option.iter
                (fun ready -> t.readiness <- ready :: t.readiness)
                until
          | None -> ());
          pos := to_;
          Partial_parse.Done
            (Tree.make Node_type.none [||] ~length:(to_ - from))))

let take_readiness t =
  let pending = t.readiness in
  t.readiness <- [];
  List.rev pending
