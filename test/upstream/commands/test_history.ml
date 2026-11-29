(* Based on @codemirror/commands test/test-history.ts at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT). *)

open Codemirror_ml_commands.History

(* A small, array-backed state algebra for running the history traces without
   EditorState. Section composition and rebase follow @codemirror/state 6.7.6
   src/change.ts, copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT). *)
module Fixture = struct
  type document = int array
  type section = Keep of int | Replace of int * document
  type changes = section list
  type mapping = changes

  let units s =
    Array.init (String.length s) (fun i ->
        let n = Char.code s.[i] in
        if n > 127 then invalid_arg "ASCII fixture";
        n)

  let text doc = String.init (Array.length doc) (fun i -> Char.chr doc.(i))
  let empty = function [] | [ Keep _ ] -> true | _ -> false

  let add ?(join = false) out section =
    match (section, !out) with
    | (Keep 0 | Replace (0, [||])), _ -> ()
    | Keep n, Keep m :: rest -> out := Keep (m + n) :: rest
    | Replace (n, contents), Replace (m, prev) :: rest
      when join
           || (n = 0 && m = 0)
           || (Array.length contents = 0 && Array.length prev = 0) ->
        out := Replace (m + n, Array.append prev contents) :: rest
    | _ -> out := section :: !out

  let walk changes keep replace =
    let rec loop pos = function
      | [] -> pos
      | Keep n :: rest ->
          keep pos n;
          loop (pos + n) rest
      | Replace (n, inserted) :: rest ->
          replace pos n inserted;
          loop (pos + n) rest
    in
    loop 0 changes

  let apply changes doc =
    let pieces = ref [] in
    let push piece = pieces := piece :: !pieces in
    let size =
      walk changes
        (fun pos n -> push (Array.sub doc pos n))
        (fun _ _ inserted -> push inserted)
    in
    if size <> Array.length doc then invalid_arg "fixture change length";
    Array.concat (List.rev !pieces)

  let invert_changes changes doc =
    let sections = ref [] in
    ignore
      (walk changes
         (fun _ n -> sections := Keep n :: !sections)
         (fun pos n inserted ->
           sections :=
             Replace (Array.length inserted, Array.sub doc pos n) :: !sections));
    List.rev !sections

  let invert_mapping changes =
    List.map
      (function
        | Keep n -> Keep n
        | Replace (n, s) -> Replace (Array.length s, Array.make n 0))
      changes

  let iter_changes f changes =
    let rec gather range contents = function
      | Replace (n, ins) :: rest ->
          gather
            {
              range with
              to_before = range.to_before + n;
              to_after = range.to_after + Array.length ins;
            }
            (ins :: contents) rest
      | rest -> (range, Array.concat (List.rev contents), rest)
    in
    let rec loop before after = function
      | [] -> ()
      | Keep n :: rest -> loop (before + n) (after + n) rest
      | Replace _ :: _ as rest ->
          let initial =
            {
              from_before = before;
              to_before = before;
              from_after = after;
              to_after = after;
            }
          in
          let range, content, rest = gather initial [] rest in
          f range content;
          loop range.to_before range.to_after rest
    in
    loop 0 0 changes

  type iterator = {
    mutable rest : changes;
    mutable index : int;
    mutable offset : int;
    mutable len : int;
    mutable ins : int;
    mutable inserted : document;
  }

  let advance it =
    it.index <- it.index + 1;
    it.offset <- 0;
    match it.rest with
    | [] ->
        it.len <- 0;
        it.ins <- -2;
        it.inserted <- [||]
    | Keep n :: rest ->
        it.rest <- rest;
        it.len <- n;
        it.ins <- -1;
        it.inserted <- [||]
    | Replace (n, s) :: rest ->
        it.rest <- rest;
        it.len <- n;
        it.ins <- Array.length s;
        it.inserted <- s

  let iterator rest =
    let it =
      { rest; index = 0; offset = 0; len = 0; ins = -2; inserted = [||] }
    in
    advance it;
    it

  let finished it = it.ins = -2

  let forward it n =
    if n = it.len then advance it
    else (
      it.len <- it.len - n;
      it.offset <- it.offset + n)

  let forward_output it n =
    if it.ins = -1 then forward it n
    else if n = it.ins then advance it
    else (
      it.ins <- it.ins - n;
      it.offset <- it.offset + n)

  let map ~before changes over =
    if empty over then changes
    else
      let a = iterator changes and b = iterator over and out = ref [] in
      let inserted = ref 0 in
      let rec map_sections () =
        if (finished a && b.len <> 0) || (finished b && a.len <> 0) then
          invalid_arg "fixture rebase length"
        else if a.ins = -1 && b.ins = -1 then (
          let n = min a.len b.len in
          add out (Keep n);
          forward a n;
          forward b n;
          map_sections ())
        else if
          b.ins >= 0
          && (a.ins < 0 || !inserted = a.index
             || a.offset = 0
                && (b.len < a.len || (b.len = a.len && not before)))
        then (
          add out (Keep b.ins);
          let left = ref b.len in
          while !left > 0 do
            let piece = min a.len !left in
            if a.ins >= 0 && !inserted < a.index && a.len <= piece then (
              add out (Replace (0, a.inserted));
              inserted := a.index);
            forward a piece;
            left := !left - piece
          done;
          advance b;
          map_sections ())
        else if a.ins >= 0 then (
          let rec consume kept left =
            if left = 0 then (kept, left)
            else if b.ins = -1 then (
              let piece = min left b.len in
              forward b piece;
              consume (kept + piece) (left - piece))
            else if b.ins = 0 && b.len < left then (
              let piece = b.len in
              advance b;
              consume kept (left - piece))
            else (kept, left)
          in
          let kept, left = consume 0 a.len in
          let content = if !inserted < a.index then a.inserted else [||] in
          add out (Replace (kept, content));
          inserted := a.index;
          forward a (a.len - left);
          map_sections ())
        else if finished a && finished b then List.rev !out
        else invalid_arg "fixture rebase length"
      in
      map_sections ()

  let compose first second =
    if empty first then second
    else if empty second then first
    else
      let a = iterator first and b = iterator second and out = ref [] in
      let rec compose_sections join =
        if finished a && finished b then List.rev !out
        else if a.ins = 0 then (
          add ~join out (Replace (a.len, [||]));
          advance a;
          compose_sections join)
        else if b.len = 0 && not (finished b) then (
          add ~join out (Replace (0, b.inserted));
          advance b;
          compose_sections join)
        else if finished a || finished b then
          invalid_arg "fixture compose length"
        else
          let output_len = if a.ins < 0 then a.len else a.ins in
          let n = min output_len b.len and prev = !out in
          let section =
            match (a.ins, b.ins) with
            | -1, -1 -> Keep n
            | -1, _ -> Replace (n, if b.offset = 0 then b.inserted else [||])
            | _, -1 ->
                Replace
                  ( (if a.offset = 0 then a.len else 0),
                    Array.sub a.inserted a.offset n )
            | _ ->
                Replace
                  ( (if a.offset = 0 then a.len else 0),
                    if b.offset = 0 then b.inserted else [||] )
          in
          add ~join out section;
          let new_section =
            match (!out, prev) with _ :: tail, _ -> tail == prev | _ -> false
          in
          let join =
            (a.ins > n || (b.ins >= 0 && b.len > n)) && (join || new_section)
          in
          forward_output a n;
          forward b n;
          compose_sections join
      in
      compose_sections false

  let of_specs length specs =
    let sections = ref [] and pos = ref 0 in
    let flush () =
      add sections (Keep (length - !pos));
      let changes = List.rev !sections in
      sections := [];
      pos := 0;
      changes
    in
    let rec consume previous = function
      | [] -> compose previous (map ~before:false (flush ()) previous)
      | (from_, to_, inserted) :: rest ->
          if from_ < 0 || from_ > to_ || to_ > length then
            invalid_arg "fixture change range";
          if from_ = to_ && Array.length inserted = 0 then consume previous rest
          else
            let previous =
              if from_ < !pos then
                compose previous (map ~before:false (flush ()) previous)
              else previous
            in
            add sections (Keep (from_ - !pos));
            add sections (Replace (to_ - from_, inserted));
            pos := to_;
            consume previous rest
    in
    consume (if length = 0 then [] else [ Keep length ]) specs

  let map_pos assoc pos changes =
    let rec loop before after = function
      | [] ->
          if pos > before then invalid_arg "fixture selection outside change";
          after
      | Keep n :: _ when before + n > pos -> after + pos - before
      | Keep n :: rest -> loop (before + n) (after + n) rest
      | Replace (n, inserted) :: rest ->
          let boundary = before + n in
          if
            boundary > pos
            || (boundary = pos && n = 0 && assoc = Associate_before)
          then
            if pos = before || assoc = Associate_before then after
            else after + Array.length inserted
          else loop boundary (after + Array.length inserted) rest
    in
    loop 0 0 changes

  type range = { from_ : int; to_ : int; backward : bool }
  type selection = { ranges : range list; main : int }

  let single anchor head =
    {
      ranges =
        [
          {
            from_ = min anchor head;
            to_ = max anchor head;
            backward = head < anchor;
          };
        ];
      main = 0;
    }

  let cursor p = single p p

  let cursors ps =
    {
      ranges = List.map (fun p -> { from_ = p; to_ = p; backward = false }) ps;
      main = 0;
    }

  let range_empty r = r.from_ = r.to_
  let head r = if r.backward then r.from_ else r.to_
  let anchor r = if r.backward then r.to_ else r.from_
  let main s = List.nth s.ranges s.main
  let selection_shape s = List.map range_empty s.ranges

  let selection_equal a b =
    a.main = b.main
    && List.map (fun r -> (anchor r, head r)) a.ranges
       = List.map (fun r -> (anchor r, head r)) b.ranges

  let map_selection assoc selection changes =
    if empty changes then selection
    else
      let ranges =
        List.mapi
          (fun i r ->
            let r =
              if range_empty r then
                let p = map_pos assoc r.from_ changes in
                { r with from_ = p; to_ = p }
              else
                {
                  r with
                  from_ = map_pos Associate_after r.from_ changes;
                  to_ = map_pos Associate_before r.to_ changes;
                }
            in
            (r, i = selection.main))
          selection.ranges
        |> List.stable_sort (fun (a, _) (b, _) -> compare a.from_ b.from_)
      in
      let merge acc (r, is_main) =
        match acc with
        | (prev, prev_main) :: rest
          when r.from_ < prev.to_ || (range_empty r && r.from_ = prev.to_) ->
            ( { r with from_ = prev.from_; to_ = max r.to_ prev.to_ },
              prev_main || is_main )
            :: rest
        | _ -> (r, is_main) :: acc
      in
      let ranges = List.rev (List.fold_left merge [] ranges) in
      let rec main_index index = function
        | (_, true) :: _ -> index
        | (_, false) :: rest -> main_index (index + 1) rest
        | [] -> invalid_arg "fixture selection has no main range"
      in
      { ranges = List.map fst ranges; main = main_index 0 ranges }

  type comment = { first : int; last : int; label : string }
  type state_effect = Set of int | Add of comment | Remove of comment

  type transaction = {
    document : document;
    selection : selection;
    edits : changes;
    explicit_selection : selection option;
    time : float;
    event : string option;
    tracked : bool;
    isolate : isolation option;
    effects : state_effect list;
    old_value : int;
    old_comments : comment list;
  }

  let changes (tr : transaction) = tr.edits
  let before_document tr = tr.document
  let before_selection tr = tr.selection
  let sets_selection tr = Option.is_some tr.explicit_selection
  let time_ms tr = tr.time
  let user_event tr = tr.event
  let add_to_history tr = tr.tracked
  let isolation tr = tr.isolate
  let changes_empty = empty
  let describe changes = changes
  let iter_changed_ranges f = iter_changes (fun range _ -> f range)
  let compose_changes = compose
  let compose_mappings = compose
  let map_changes = map ~before:false
  let map_before = map ~before:true

  let map_comment comment changes =
    let first = map_pos Associate_after comment.first changes
    and last = map_pos Associate_before comment.last changes in
    if first >= last then None else Some { comment with first; last }

  let map_effect item changes =
    match item with
    | Set _ -> Some item
    | Add c -> Option.map (fun c -> Add c) (map_comment c changes)
    | Remove c -> Option.map (fun c -> Remove c) (map_comment c changes)

  let invert_effects tr =
    let inverted =
      List.filter_map
        (fun item ->
          match map_effect item (invert_mapping tr.edits) with
          | Some (Set _) -> Some (Set tr.old_value)
          | Some (Add c) -> Some (Remove c)
          | Some (Remove c) -> Some (Add c)
          | None -> None)
        tr.effects
    in
    inverted
    @ List.filter_map
        (fun c ->
          if Option.is_none (map_comment c tr.edits) then Some (Add c) else None)
        tr.old_comments
end

module History = Codemirror_ml_commands.History.Make (Fixture)
open Fixture

type view = {
  doc : document;
  sel : selection;
  history : History.t option;
  config : History.config;
  value : int;
  comments : comment list;
}

let create ?(config = History.default_config) ?(history = true) text =
  {
    doc = units text;
    sel = cursor 0;
    history = (if history then Some History.empty else None);
    config;
    value = 0;
    comments = [];
  }

let update ?(time = 2000.) ?event ?isolate ?(tracked = true) ?selection
    ?(effects = []) ?replay edits state =
  let tr =
    {
      document = state.doc;
      selection = state.sel;
      edits;
      explicit_selection = selection;
      time;
      event;
      tracked;
      isolate;
      effects;
      old_value = state.value;
      old_comments = state.comments;
    }
  in
  let history =
    match replay with
    | Some token -> Some (History.record_replay state.config token tr)
    | None ->
        Option.map (fun h -> History.record state.config h tr) state.history
  in
  let value, comments =
    List.fold_left
      (fun (value, comments) item ->
        match item with
        | Set value -> (value, comments)
        | Add c -> (value, comments @ [ c ])
        | Remove c -> (value, List.filter (fun prev -> c <> prev) comments))
      ( state.value,
        List.filter_map (fun c -> map_comment c edits) state.comments )
      effects
  in
  {
    state with
    doc = apply edits state.doc;
    sel =
      Option.value selection
        ~default:(map_selection Associate_before state.sel edits);
    history;
    value;
    comments = List.stable_sort (fun a b -> compare a.first b.first) comments;
  }

let change ?time ?event ?isolate ?tracked ?selection ?effects specs state =
  update ?time ?event ?isolate ?tracked ?selection ?effects
    (of_specs (Array.length state.doc) specs)
    state

let edit from_ to_ text = (from_, to_, units text)

let insert ?time ?event ?isolate ?tracked ?selection ?effects at text =
  change ?time ?event ?isolate ?tracked ?selection ?effects [ edit at at text ]

let type_ ?time chars state = insert ?time (Array.length state.doc) chars state

let receive ?to_ from_ chars =
  change ~tracked:false [ edit from_ (Option.value to_ ~default:from_) chars ]

let select ?event sel = change ?event ~selection:sel []
let isolate kind = change ~isolate:kind []

let replace_selection inserted state =
  let units = units inserted in
  let rec replace offset specs heads = function
    | [] -> (List.rev specs, List.rev heads)
    | r :: rest ->
        let to_after = r.from_ + offset + Array.length units in
        let offset = offset + Array.length units - (r.to_ - r.from_) in
        replace offset
          ((r.from_, r.to_, units) :: specs)
          (to_after :: heads) rest
  in
  let specs, heads = replace 0 [] [] state.sel.ranges in
  let selection = { (cursors heads) with main = state.sel.main } in
  change ~selection specs state

let check expected actual =
  if expected <> actual then failwith "unexpected observation"

let check_doc expected state =
  let actual = text state.doc in
  if expected <> actual then
    failwith (Printf.sprintf "document expected %S, got %S" expected actual)

let check_head expected state = check expected (head (main state.sel))
let check_sel expected state = check true (selection_equal expected state.sel)

let check_depth direction expected state =
  check expected (History.depth direction state.history)

let check_can_select direction expected state =
  check expected (History.has_selection direction state.history)

let run ?(success = true) ?(read_only = false) dir mode state =
  let request =
    History.plan dir mode ~read_only ~selection:state.sel state.history
  in
  check success (Option.is_some request);
  match request with
  | None -> state
  | Some request -> (
      let name = match dir with Undo -> "undo" | Redo -> "redo" in
      check true request.scroll_into_view;
      match request.action with
      | History.Selection selection ->
          check true request.filter;
          check ("select." ^ name) request.user_event;
          let changes = of_specs (Array.length state.doc) [] in
          update ~selection ~event:request.user_event ~replay:request.replay
            changes state
      | History.Edit { changes; selection; effects } ->
          check false request.filter;
          check name request.user_event;
          update ~selection ~effects ~event:request.user_event
            ~replay:request.replay changes state)

let undo ?success state = run ?success Undo Changes_only state
let redo ?success state = run ?success Redo Changes_only state
let undo_selection state = run Undo Selection_first state
let redo_selection state = run Redo Selection_first state
let rec repeat n f value = if n = 0 then value else repeat (n - 1) f (f value)
let undo_once state = undo state
let redo_once state = redo state

let history_cases =
  [
    ( "allows to undo a change",
      fun () ->
        let state = create "" |> type_ "newtext" |> undo in
        check_doc "" state );
    ( "allows to undo nearby changes in one change",
      fun () ->
        let state = create "" |> type_ "new" |> type_ "text" |> undo in
        check_doc "" state );
    ( "allows to redo a change",
      fun () ->
        let state = create "" |> type_ "newtext" |> undo |> redo in
        check_doc "newtext" state );
    ( "allows to redo nearby changes in one change",
      fun () ->
        let state = create "" |> type_ "new" |> type_ "text" |> undo |> redo in
        check_doc "newtext" state );
    ( "puts the cursor after the change on redo",
      fun () ->
        let state = create "one\n\ntwo" |> insert ~selection:(cursor 4) 3 "!" in
        let state =
          state |> select (cursor (Array.length state.doc)) |> undo |> redo
        in
        check_head 4 state );
    ( "restores selection on undo-redo-undo",
      fun () ->
        let state =
          create "1\n2\n3"
          |> select (cursor 5)
          |> insert ~selection:(cursor 6) 5 "."
          |> select (cursor 0)
          |> undo
        in
        check_head 5 state;
        let state = state |> select (cursor 0) |> redo in
        check_head 6 state;
        check_head 5 (state |> select (cursor 0) |> undo) );
    ( "tracks multiple levels of history",
      fun () ->
        let state =
          create "one" |> type_ "new" |> type_ "text" |> insert 0 "some"
        in
        check_doc "someonenewtext" state;
        let state = undo state in
        check_doc "onenewtext" state;
        let state = undo state in
        check_doc "one" state;
        let state = redo state in
        check_doc "onenewtext" state;
        let state = redo state in
        check_doc "someonenewtext" state;
        check_doc "onenewtext" (undo state) );
    ( "starts a new event when newGroupDelay elapses",
      fun () ->
        let config = History.configure ~new_group_delay_ms:1000. () in
        let state =
          create ~config "" |> type_ ~time:1000. "a" |> type_ ~time:1600. "b"
        in
        check_depth Undo 1 state;
        let state = type_ ~time:2700. "c" state in
        check_depth Undo 2 state;
        check_depth Undo 2 (state |> undo |> type_ ~time:2800. "d") );
    ( "supports a custom join predicate",
      fun () ->
        let join_to_event tr adjacent =
          let space = ref false in
          iter_changes
            (fun _ s -> if Array.length s > 0 && s.(0) = 32 then space := true)
            tr.edits;
          adjacent && not !space
        in
        let config = History.configure ~join_to_event () in
        let state =
          List.fold_left
            (fun state s -> type_ s state)
            (create ~config "")
            [ "a"; "b"; " "; "c"; "d" ]
        in
        check_doc "ab cd" state;
        let state = undo state in
        check_doc "ab" state;
        check_doc "" (undo state) );
    ( "allows changes that aren't part of the history",
      fun () ->
        let state =
          create "" |> type_ "hello" |> receive 0 "oops" |> receive 9 "!"
          |> undo
        in
        check_doc "oops!" state );
    ( "doesn't get confused by an undo not adding any redo item",
      fun () ->
        ignore
          (create "ab" |> insert 1 "cd" |> receive ~to_:4 0 "123"
         |> undo ~success:false |> redo ~success:false) );
    ( "accurately maps changes through each other",
      fun () ->
        let state =
          create "123"
          |> change [ edit 0 1 "ab"; edit 1 2 "cd"; edit 2 3 "ef" ]
          |> receive 2 "!!!!!!!!" |> undo |> redo
        in
        check_doc "ab!!!!!!!!cdef" state );
    ( "can handle complex editing sequences",
      fun () ->
        let state =
          create "" |> type_ "hello" |> isolate Before |> type_ "!"
          |> receive 0 "...." |> insert 2 "\n\n"
        in
        check_doc "..\n\n..hello!" state;
        let state = state |> receive 1 "\n\n" |> undo |> undo in
        check_doc ".\n\n...hello" state;
        check_doc ".\n\n..." (undo state) );
    ( "supports overlapping edits",
      fun () ->
        let state =
          create "" |> type_ "hello" |> isolate Before |> change [ edit 0 5 "" ]
        in
        check_doc "" state;
        let state = undo state in
        check_doc "hello" state;
        check_doc "" (undo state) );
    ( "supports overlapping edits that aren't collapsed",
      fun () ->
        let state =
          create "" |> receive 0 "h" |> type_ "ello" |> isolate Before
          |> change [ edit 0 5 "" ]
        in
        check_doc "" state;
        let state = undo state in
        check_doc "hello" state;
        check_doc "h" (undo state) );
    ( "supports overlapping unsynced deletes",
      fun () ->
        let state =
          create "" |> type_ "hi" |> isolate Before |> type_ "hello"
          |> receive ~to_:7 0 ""
        in
        check_doc "" state;
        check_doc "" (undo ~success:false state) );
    ( "can go back and forth through history multiple times",
      fun () ->
        let state =
          create "" |> type_ "one" |> type_ " two" |> isolate Before
          |> type_ " three" |> insert 0 "zero " |> isolate Before
          |> insert 0 "\n\n" |> insert 0 "top"
        in
        ignore
          (repeat 3
             (fun state ->
               let state = repeat 4 undo_once state in
               check_doc "" state;
               let state = repeat 4 redo_once state in
               check_doc "top\n\nzero one two three" state;
               state)
             state) );
    ( "supports non-tracked changes next to tracked changes",
      fun () ->
        check_doc "zzz"
          (create "" |> type_ "o" |> insert 0 "\n\n" |> receive 3 "zzz" |> undo)
    );
    ( "can go back and forth through history when preserving items",
      fun () ->
        let state =
          create "" |> type_ "one" |> type_ " two" |> isolate Before
        in
        let state =
          state
          |> receive (Array.length state.doc) "xxx"
          |> type_ " three" |> insert 0 "zero " |> isolate Before
          |> insert 0 "\n\n" |> insert 0 "top" |> receive 0 "yyy"
        in
        ignore
          (repeat 3
             (fun state ->
               let state = repeat 4 undo_once state in
               check_doc "yyyxxx" state;
               let state = repeat 4 redo_once state in
               check_doc "yyytop\n\nzero one twoxxx three" state;
               state)
             state) );
    ( "restores selection on undo",
      fun () ->
        let state =
          create "" |> type_ "hi" |> isolate Before |> select (single 0 2)
        in
        let expected = state.sel in
        let state = change [ edit 0 2 ""; edit 0 0 "hello" ] state in
        let redo_expected = state.sel in
        let state = undo state in
        check_sel expected state;
        check_sel redo_expected (redo state) );
    ( "restores the selection before the first change in an item (#46)",
      fun () ->
        let state =
          create ""
          |> insert ~selection:(cursor 1) 0 "a"
          |> insert ~selection:(cursor 2) 1 "b"
          |> undo
        in
        check_doc "" state;
        check 0 (anchor (main state.sel)) );
    ( "doesn't merge document changes if there's a selection change in between",
      fun () ->
        let state =
          create "" |> type_ "hi"
          |> select (single 0 2)
          |> replace_selection "hello"
        in
        check_depth Undo 2 state );
    ( "rebases selection on undo",
      fun () ->
        let state =
          create "" |> type_ "hi" |> isolate Before
          |> select (single 0 2)
          |> insert 0 "hello" |> receive 0 "---" |> undo
        in
        check 5 (head (List.hd state.sel.ranges)) );
    ( "supports querying for the undo and redo depth",
      fun () ->
        let depths (u, r) state =
          check_depth Undo u state;
          check_depth Redo r state
        in
        let state = create "" |> type_ "a" in
        depths (1, 0) state;
        let state = receive 0 "b" state in
        depths (1, 0) state;
        let state = undo state in
        depths (0, 1) state;
        depths (1, 0) (redo state) );
    ( "all functions gracefully handle EditorStates without history",
      fun () ->
        let state = create ~history:false "" in
        check_depth Undo 0 state;
        check_depth Redo 0 state;
        ignore (state |> undo ~success:false |> redo ~success:false) );
    ( "truncates history",
      fun () ->
        let config = History.configure ~min_depth:10 () in
        let state =
          repeat 40
            (fun s -> s |> type_ "a" |> isolate Before)
            (create ~config "")
        in
        check true (History.depth Undo state.history < 40) );
    ( "doesn't undo selection-only transactions",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        check_head 2 (state |> select (cursor 2) |> undo ~success:false) );
    ( "isolates transactions when asked to",
      fun () ->
        let state =
          create ""
          |> insert ~isolate:After 0 "a"
          |> insert 1 "a"
          |> insert ~isolate:After 2 "c"
          |> insert 3 "d" |> insert ~isolate:Full 4 "e" |> insert 5 "f"
        in
        check_depth Undo 5 state );
    ( "can group events around a non-history transaction",
      fun () ->
        let state =
          create "" |> insert 0 "a" |> receive 1 "b" |> insert 1 "c" |> undo
        in
        check_doc "b" state );
    ( "properly maps selections through non-history changes",
      fun () ->
        let state =
          create "abc"
          |> select (cursors [ 0; 1; 2 ])
          |> change [ edit 0 3 "d" ]
          |> change ~tracked:false [ edit 0 0 "x"; edit 1 1 "y" ]
          |> undo
        in
        check_doc "xabcy" state;
        check [ 0; 2; 3 ] (List.map (fun r -> r.from_) state.sel.ranges) );
    ( "restores selection on redo",
      fun () ->
        let state =
          create "a\nb\nc\n"
          |> select (cursors [ 1; 3; 5 ])
          |> replace_selection "-"
          |> select (cursor 0)
          |> undo
          |> select (cursor 0)
          |> redo
        in
        check [ 2; 5; 8 ] (List.map head state.sel.ranges) );
  ]

let selection_cases =
  [
    ( "allows to undo a change",
      fun () -> check_doc "" (create "" |> type_ "newtext" |> undo_selection) );
    ( "allows to undo selection-only transactions",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        check_head 0 (state |> select (cursor 2) |> undo_selection) );
    ( "merges selection-only transactions from keyboard",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let select = select ~event:"select" in
        check_head 0
          (state
          |> select (cursor 2)
          |> select (cursor 3)
          |> select (cursor 1)
          |> undo_selection) );
    ( "doesn't merge selection-only transactions from other sources",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let state =
          state
          |> select (cursor 2)
          |> select (cursor 3)
          |> select (cursor 1)
          |> undo_selection
        in
        check_head 3 state;
        let state = undo_selection state in
        check_head 2 state;
        check_head 0 (undo_selection state) );
    ( "doesn't merge selection-only transactions if they change the number of \
       selections",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let select = select ~event:"select" in
        let state =
          state
          |> select (cursor 2)
          |> select (cursors [ 1; 3 ])
          |> select (cursor 1)
          |> undo_selection
        in
        check 2 (List.length state.sel.ranges);
        check_head 0 (undo_selection state) );
    ( "doesn't merge selection-only transactions if a selection changes empty \
       state",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let select = select ~event:"select" in
        let state =
          state
          |> select (cursor 2)
          |> select (single 2 3)
          |> select (cursor 1)
          |> undo_selection
        in
        check 2 (anchor (main state.sel));
        check_head 3 state;
        check_head 0 (undo_selection state) );
    ( "allows to redo a change",
      fun () ->
        check_doc "newtext"
          (create "" |> type_ "newtext" |> undo_selection |> redo_selection) );
    ( "allows to redo selection-only transactions",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        check_head 2
          (state |> select (cursor 2) |> undo_selection |> redo_selection) );
    ( "only changes selection",
      fun () ->
        let state = create "" |> type_ "hi" |> isolate Before in
        let selection = state.sel in
        let state = select (single 0 2) state in
        let selection_2 = state.sel in
        let state = undo_selection state in
        check_sel selection state;
        check_doc "hi" state;
        let state = redo_selection state in
        check_sel selection_2 state;
        let state = state |> replace_selection "hello" |> undo_selection in
        check_sel selection_2 state;
        check_head 5 (redo state) );
    ( "can undo a selection through remote changes",
      fun () ->
        let state = create "" |> type_ "hello" in
        let selection = state.sel in
        let state =
          state |> select (single 0 2) |> receive 0 "oops" |> receive 9 "!"
        in
        check_sel (single 4 6) state;
        let state = undo_selection state in
        check_doc "oopshello!" state;
        check_sel selection state );
    ( "preserves text inserted inside a change",
      fun () ->
        check_doc "x" (create "" |> type_ "1234" |> receive 2 "x" |> undo) );
    ( "can be queried",
      fun () ->
        let state = create "abc" in
        check_can_select Undo false state;
        check_can_select Redo false state;
        let state = select (cursor 3) state in
        check_can_select Undo true state;
        check_can_select Redo false state;
        let state = undo_selection state in
        check_can_select Undo false state;
        check_can_select Redo true state );
  ]

let comments_string state =
  String.concat ","
    (List.map (fun c -> Printf.sprintf "%s@%d" c.label c.first) state.comments)

let comment first last label = Add { first; last; label }

let effect_cases =
  [
    ( "includes inverted effects in the history",
      fun () ->
        let set value = change ~isolate:Before ~effects:[ Set value ] [] in
        let state = create "" |> set 10 |> set 20 in
        check 20 state.value;
        let state = undo state in
        check 10 state.value;
        let state = undo state in
        check 0 state.value;
        let state = redo state in
        check 10 state.value;
        let state = redo state in
        check 20 state.value;
        let state = undo state in
        check 10 state.value;
        check 20 (redo state).value );
    ( "can map effects",
      fun () ->
        let state =
          create "one two foo"
          |> change ~isolate:Full ~effects:[ comment 0 3 "c1" ] []
        in
        check "c1@0" (comments_string state);
        let state =
          state
          |> change ~isolate:Full
               ~effects:[ comment 6 9 "c2" ]
               [ edit 3 4 "---" ]
        in
        check "c1@0,c2@6" (comments_string state);
        let state = receive 0 "---" state in
        check "c1@3,c2@9" (comments_string state);
        let state = undo state in
        check_doc "---one two foo" state;
        check "c1@3" (comments_string state);
        let state = undo state in
        check "" (comments_string state);
        let state = redo state in
        check "c1@3" (comments_string state);
        let state = redo state in
        check "c1@3,c2@9" (comments_string state);
        check_doc "---one---two foo" state;
        let state =
          state |> undo |> receive ~to_:11 10 "---"
          |> change ~isolate:Full ~effects:[ comment 13 16 "c3" ] []
        in
        check "c1@3,c3@13" (comments_string state);
        let state = undo state in
        check_doc "---one two---foo" state;
        check "c1@3" (comments_string state);
        check "c1@3,c3@13" (comments_string (redo state)) );
    ( "can restore comments lost through deletion",
      fun () ->
        let state =
          create "123456"
          |> change ~isolate:Full ~effects:[ comment 3 5 "c1" ] []
          |> change [ edit 2 6 "" ]
        in
        check "" (comments_string state);
        check "c1@3" (comments_string (undo state)) );
  ]

let snapshot_case =
  ( "survives serialization (typed snapshot)",
    fun () ->
      let state =
        create "abcd" |> change [ edit 3 4 "" ] |> insert 0 "d" |> undo
      in
      let saved = History.snapshot (Option.get state.history) in
      let restored = Result.get_ok (History.restore saved) in
      let state =
        { (create "abc") with sel = state.sel; history = Some restored }
      in
      check_doc "abc" state;
      let state = redo state in
      check_doc "dabc" state;
      check_doc "abcd" (state |> undo |> undo) )

let supplemental_cases =
  [
    ( "uses a strict time cutoff and dotted user-event families",
      fun () ->
        let examples =
          [
            (499., None, 1);
            (500., None, 2);
            (499., Some "input.type.custom", 1);
            (499., Some "delete.backward", 1);
            (499., Some "input.typewriter", 2);
            (499., Some "input.paste", 2);
            (499., Some "deleteAll", 2);
          ]
        in
        List.iter
          (fun (delay, event, depth) ->
            let state =
              create "" |> insert ~time:2000. 0 "a"
              |> insert ~time:(2000. +. delay) ?event 1 "b"
            in
            check_depth Undo depth state)
          examples );
    ( "only composition updates bypass time, selection, and join checks",
      fun () ->
        let config = History.configure ~join_to_event:(fun _ _ -> false) () in
        let start = create ~config "xy" |> insert 2 "a" |> select (cursor 1) in
        let compose name = start |> insert ~time:3000. ~event:name 0 "b" in
        let update = compose "input.type.compose" in
        check_depth Undo 1 update;
        check_can_select Undo false update;
        check_doc "xy" (undo update);
        check_depth Undo 2 (compose "input.type.compose.start");
        check_depth Undo 2 (compose "input.type.compose.subtype") );
    ( "untracked isolation applies before rebase",
      fun () ->
        List.iter
          (fun (isolation, expected_depth) ->
            let state =
              create "zz" |> insert 2 "a"
              |> insert ~isolate:isolation ~tracked:false 0 "r"
              |> insert 4 "b"
            in
            check_depth Undo expected_depth state)
          [ (After, 1); (Before, 2); (Full, 2) ] );
    ( "moves selection snapshots to the sentinel when the last effect is lost",
      fun () ->
        let state =
          create "word"
          |> select (cursor 4)
          |> change ~effects:[ comment 1 2 "gone" ] []
          |> select (cursor 0)
        in
        check_depth Undo 1 state;
        let state = receive ~to_:3 0 "" state in
        check "" (comments_string state);
        check_depth Undo 0 state;
        let state = undo_selection state in
        check_head 1 state;
        check_head 0 (undo_selection state) );
    ( "selection commands remain available in read-only mode",
      fun () ->
        let state =
          create "" |> insert ~selection:(cursor 1) 0 "a" |> select (cursor 0)
        in
        let state =
          run ~read_only:true ~success:false Undo Changes_only state
        in
        let state = run ~read_only:true Undo Selection_first state in
        check_head 1 state;
        check_doc "a" state;
        let state = run ~read_only:true Undo Selection_first state in
        check_doc "" state;
        check_doc "a" (run ~read_only:true Redo Selection_first state) );
    ( "replays a change that splits a surrogate pair in UTF-16 units",
      fun () ->
        let initial =
          {
            (create "") with
            doc = [| 0x61; 0xd83d; 0xde00; 0x62 |];
            sel = single 3 1;
          }
        in
        let state = change [ edit 1 2 "" ] initial in
        check [| 0x61; 0xde00; 0x62 |] state.doc;
        let state = state |> receive 2 "x" |> undo in
        check [| 0x61; 0xd83d; 0xde00; 0x78; 0x62 |] state.doc;
        check_sel (single 3 1) state;
        check [| 0x61; 0xde00; 0x78; 0x62 |] (redo state).doc );
    ( "retains the latest 201 selection snapshots and deduplicates",
      fun () ->
        let state = create (String.make 202 'x') in
        let state =
          List.fold_left
            (fun s n -> select (cursor n) s)
            state
            (List.init 202 (( + ) 1))
        in
        let state = state |> select (cursor 202) |> select (cursor 202) in
        let state = repeat 201 undo_selection state in
        check_head 2 state;
        check_can_select Undo false state );
    ( "restoration keeps the event slot and discards transient effects",
      fun () ->
        let state = create "" |> change ~effects:[ Set 10 ] [] in
        let saved = History.snapshot (Option.get state.history) in
        let restored = Result.get_ok (History.restore saved) in
        let state = { state with history = Some restored } in
        check_depth Undo 1 state;
        let state = undo state in
        check 10 state.value;
        check_depth Undo 0 state;
        check_depth Redo 0 state;
        check_can_select Redo true state;
        let invalid =
          {
            saved with
            done_events =
              saved.done_events @ [ { edit = None; selections_after = [] } ];
          }
        in
        check (Error (History.Misplaced_selection_sentinel Undo))
          (History.restore invalid) );
    ( "combines explicit history settings across extensions",
      fun () ->
        let a =
          History.configure ~min_depth:4 ~new_group_delay_ms:1000.
            ~join_to_event:(fun _ _ -> false)
            ()
        and b =
          History.configure ~min_depth:8 ~new_group_delay_ms:500.
            ~join_to_event:(fun _ adjacent -> not adjacent)
            ()
        in
        let config = History.combine_config [ a; b ] in
        let start = create ~config "gap" |> insert ~time:2000. 0 "a" in
        check_depth Undo 1 (start |> insert ~time:2499. 4 "b");
        check_depth Undo 2 (start |> insert ~time:2500. 4 "b");
        let pruned =
          repeat 29 (fun s -> type_ "a" (isolate Before s)) (create ~config "")
        in
        check_depth Undo 11 pruned );
    ( "selection-only updates preserve redo and tracked edits discard it",
      fun () ->
        let state =
          create "a"
          |> insert ~selection:(cursor 2) 1 "b"
          |> undo
          |> select (cursor 1)
        in
        check_depth Redo 1 state;
        let state = insert 0 "c" state in
        check_depth Redo 0 state;
        ignore (redo ~success:false state) );
  ]

let state_history_case () =
  let open Codemirror_ml_state in
  let module State_history = Codemirror_ml_commands.State_history in
  let marker : int option State_effect.key =
    State_effect.define
      ~map:(fun value mapping ->
        Some (Option.map (Change_desc.map_pos mapping) value))
      ()
  in
  let marker_field =
    State_field.define
      ~create:(fun _ -> None)
      ~update:(fun previous tr ->
        match
          List.find_map (State_effect.get marker) (Transaction.effects tr)
        with
        | Some value -> value
        | None ->
            let mapping = Change_set.desc (Transaction.changes tr) in
            Option.map (Change_desc.map_pos mapping) previous)
      ()
  in
  let invert_marker tr =
    if List.exists (State_effect.is marker) (Transaction.effects tr) then
      [
        State_effect.of_ marker
          (Editor_state.field (Transaction.start_state tr) marker_field);
      ]
    else []
  in
  let is_replay tr =
    Transaction.is_user_event tr "undo" || Transaction.is_user_event tr "redo"
  in
  let replay_seen = Annotation.define () in
  let extensions =
    Extension.group
      [
        State_history.history ();
        State_field.extension marker_field;
        Facet.of_ State_history.inverted_effects invert_marker;
        Facet.of_ Editor_state.change_filter (fun tr ->
            if is_replay tr then Editor_state.Cancel else Editor_state.Allow);
        Facet.of_ Editor_state.transaction_filter (fun tr ->
            if is_replay tr then Editor_state.Specs []
            else Editor_state.Transaction tr);
        Facet.of_ Editor_state.transaction_extender (fun tr ->
            if is_replay tr then
              Some
                {
                  added_effects = [];
                  added_annotations = [ Annotation.of_ replay_seen () ];
                }
            else None);
      ]
  in
  let str value = Change_set.String (Utf16.of_utf8 value) in
  let state =
    Editor_state.create ~doc:(str "word")
      ~selection:(Editor_selection.single 1)
      ~extensions
      ~clock:(fun () -> 2000.)
      ()
  in
  let insert ?(annotations = []) ?(effects = []) ?selection at text state =
    let changes =
      Change_set.Edit { from = at; to_ = None; insert = Some (str text) }
    in
    let spec = Transaction.spec ~changes ~annotations ~effects ?selection () in
    Transaction.state (Editor_state.update state [ spec ])
  in
  let receive at text =
    insert
      ~annotations:
        [
          Annotation.of_ Transaction.add_to_history false;
          Annotation.of_ Transaction.remote true;
        ]
      at text
  in
  let check_state text head marker state =
    check text (Utf16.to_utf8 (Editor_state.slice_doc state ()));
    let selection = Editor_state.selection state in
    check head (Selection_range.head (Editor_selection.main selection));
    check marker (Editor_state.field state marker_field)
  in
  let replay command user_event state =
    let tr = Option.get (command state) in
    check true (Transaction.start_state tr == state);
    check (Some user_event) (Transaction.annotation tr Transaction.user_event);
    check (Some ()) (Transaction.annotation tr replay_seen);
    check true (Transaction.scroll_into_view tr);
    Transaction.state tr
  in
  let undo state = replay State_history.undo "undo" state
  and redo state = replay State_history.redo "redo" state in
  let state =
    state
    |> insert ~selection:(Editor_selection.single 5) 4 "a"
    |> insert ~selection:(Editor_selection.single 6) 5 "b"
    |> insert
         ~annotations:[ Annotation.of_ State_history.isolate_history Full ]
         ~effects:[ State_effect.of_ marker (Some 6) ]
         ~selection:(Editor_selection.single 7)
         6 "c"
    |> receive 0 "R"
  in
  check_state "Rwordabc" 8 (Some 7) state;
  let state = undo state in
  check_state "Rwordab" 7 None state;
  let state = undo state in
  check_state "Rword" 2 None state;
  check true (Option.is_none (State_history.undo state));
  let state = state |> receive 0 "S" |> redo |> redo in
  check_state "SRwordabc" 9 (Some 8) state;
  check true (Option.is_none (State_history.redo state))

let run_cases group cases =
  List.iter
    (fun (name, test) ->
      try test ()
      with exn ->
        failwith (group ^ " / " ^ name ^ ": " ^ Printexc.to_string exn))
    cases

let () =
  run_cases "history" history_cases;
  run_cases "history / undoSelection" selection_cases;
  run_cases "history / effects" effect_cases;
  run_cases "history / JSON" [ snapshot_case ];
  run_cases "history / supplemental" supplemental_cases;
  run_cases "history / State integration"
    [
      ( "rebases grouped and isolated history on both branches",
        state_history_case );
    ];
  Printf.printf
    "Passed %d direct upstream history cases, 1 adapted snapshot case, %d \
     supplemental cases, and 1 State integration case\n\
     %!"
    (List.length history_cases
    + List.length selection_cases
    + List.length effect_cases)
    (List.length supplemental_cases)
