(* Port of @lezer/lr 1.4.13 src/stack.ts, revision
   df257eb65972a2eefef4c938108c6a0a5363eef5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT, see LICENSE. *)

open Lezer_common

module Int_buffer = struct
  type t = { mutable data : int array; mutable length : int }

  let create () = { data = [||]; length = 0 }
  let get t index = t.data.(index)
  let set t index value = t.data.(index) <- value

  let reserve t needed =
    if needed > Array.length t.data then (
      let data = Array.make (max needed (max 12 (2 * Array.length t.data))) 0 in
      Array.blit t.data 0 data 0 t.length;
      t.data <- data)

  let suffix t offset =
    let length = t.length - offset in
    { data = Array.sub t.data offset length; length }
end

(* A child stack shares its predecessor's output up to [base]. A parent
   link retains only output, so abandoned branches can release their frames
   and contexts. The editable suffix always belongs to the current stack. *)
type output = { buffer : Int_buffer.t; base : int; parent : output option }

type env = {
  tables : Tables.t;
  node_set : Node_set.t;
  parser : Parser.t;
  stream : Token.Input_stream.t;
  store_reused : Tree.t -> int;
  big_reduction : int -> int -> unit;
  dialect_enabled : int -> bool;
  get_name : int -> string option;
  start_pos : int;
}

type 'ctx t = {
  env : env;
  frames : Int_buffer.t;
  output : output;
  mutable state : int;
  mutable reduce_pos : int;
  mutable pos : int;
  mutable score : int;
  mutable current_context : 'ctx stack_context option;
  mutable look_ahead : int;
}

and 'ctx stack_context = { tracker : 'ctx tracker; value : 'ctx; hash : int }

and 'ctx tracker = {
  start : 'ctx;
  shift : ('ctx -> int -> 'ctx t -> Token.Input_stream.t -> 'ctx) option;
  reduce : ('ctx -> int -> 'ctx t -> Token.Input_stream.t -> 'ctx) option;
  reuse : ('ctx -> Tree.t -> 'ctx t -> Token.Input_stream.t -> 'ctx) option;
  hash_context : 'ctx -> int;
  strict : bool;
}

let tracker ?shift ?reduce ?reuse ?(hash = fun _ -> 0) ?(strict = true) ~start
    () =
  { start; shift; reduce; reuse; hash_context = hash; strict }

let make_context tracker value =
  let hash = if tracker.strict then tracker.hash_context value else 0 in
  { tracker; value; hash }

let start ~tables ~node_set ~parser ~stream ~tracker ~store_reused
    ~big_reduction ~dialect_enabled ~get_name ~state ~pos =
  {
    env =
      {
        tables;
        node_set;
        parser;
        stream;
        store_reused;
        big_reduction;
        dialect_enabled;
        get_name;
        start_pos = pos;
      };
    frames = Int_buffer.create ();
    output = { buffer = Int_buffer.create (); base = 0; parent = None };
    state;
    reduce_pos = pos;
    pos;
    score = 0;
    current_context =
      Option.map (fun tracker -> make_context tracker tracker.start) tracker;
    look_ahead = 0;
  }

let pos t = t.pos
let parser t = t.env.parser
let dialect_enabled t dialect = t.env.dialect_enabled dialect
let get_name t term = t.env.get_name term
let context t = Option.map (fun current -> current.value) t.current_context
let buffer_length t = t.output.buffer.length
let buffer_end t = t.output.base + buffer_length t
let depth t = t.frames.length

let last_frame_start t =
  let length = depth t in
  if length = 0 then None else Some (Int_buffer.get t.frames (length - 2))

let buffer_last_end t =
  let length = buffer_length t in
  if length = 0 then None
  else Some (Int_buffer.get t.output.buffer (length - 2))

let context_hash t =
  match t.current_context with None -> 0 | Some current -> current.hash

let strict_context t =
  match t.current_context with
  | None -> false
  | Some current -> current.tracker.strict

let push_state t state start =
  let frames = t.frames in
  let index = depth t in
  Int_buffer.reserve frames (index + 3);
  Int_buffer.set frames index t.state;
  Int_buffer.set frames (index + 1) start;
  Int_buffer.set frames (index + 2) (buffer_end t);
  frames.length <- index + 3;
  t.state <- state

let write_node buffer index term start end_ size =
  Int_buffer.set buffer index term;
  Int_buffer.set buffer (index + 1) start;
  Int_buffer.set buffer (index + 2) end_;
  Int_buffer.set buffer (index + 3) size

let append_node t term start end_ size =
  let buffer = t.output.buffer in
  let top = buffer.length in
  Int_buffer.reserve buffer (top + 4);
  write_node buffer top term start end_ size;
  buffer.length <- top + 4

let sink_node t term start end_ size =
  let buffer = t.output.buffer in
  let top = buffer.length in
  let rec has_skipped_node index =
    index > 0
    && Int_buffer.get buffer (index - 2) > end_
    && (Int_buffer.get buffer (index - 1) >= 0 || has_skipped_node (index - 4))
  in
  let rec find_index index =
    if index > 0 && Int_buffer.get buffer (index - 2) > end_ then
      find_index (index - 4)
    else index
  in
  if
    top > 0
    && (Int_buffer.get buffer (top - 4) <> Constants.err
       || Int_buffer.get buffer (top - 1) < 0)
    && has_skipped_node top
  then (
    let index = find_index top in
    let moved = top - index in
    Int_buffer.reserve buffer (top + 4);
    Array.blit buffer.data index buffer.data (index + 4) moved;
    let size = if size > 4 then max 4 (size - moved) else size in
    write_node buffer index term start end_ size;
    buffer.length <- top + 4)
  else append_node t term start end_ size

let store_node ?(must_sink = false) t term start end_ size =
  let buffer = t.output.buffer in
  let top = buffer.length and frames = depth t in
  if
    term = Constants.err && top > 0
    && (frames = 0 || Int_buffer.get t.frames (frames - 1) < buffer_end t)
    && Int_buffer.get buffer (top - 4) = Constants.err
    && Int_buffer.get buffer (top - 1) >= 0
    && (start = end_ || Int_buffer.get buffer (top - 2) >= start)
  then (if start <> end_ then Int_buffer.set buffer (top - 2) end_)
  else if must_sink && t.pos <> end_ then sink_node t term start end_ size
  else append_node t term start end_ size

let split t =
  let output = t.output in
  let buffer = output.buffer in
  let top = buffer.length in
  (* Trailing error and skipped records may need to be rewritten. Keep
     those records local to each branch. *)
  let top =
    if top > 0 && Int_buffer.get buffer (top - 4) = Constants.err then top - 4
    else top
  in
  let rec cut index =
    if index > 0 && Int_buffer.get buffer (index - 2) > t.reduce_pos then
      cut (index - 4)
    else index
  in
  let offset = cut top in
  let parent = if offset = 0 then output.parent else Some output in
  {
    t with
    frames = Int_buffer.suffix t.frames 0;
    output =
      {
        buffer = Int_buffer.suffix buffer offset;
        base = output.base + offset;
        parent;
      };
  }

let buffer_cursor t =
  let module Cursor = Tree_build.Buffer_cursor in
  let rec cursor output index position =
    let segment = ref output
    and index = ref index
    and position = ref position in
    let move_to_parent () =
      if !index = 0 then
        match !segment.parent with
        | None -> ()
        | Some parent ->
            index := !segment.base - parent.base;
            segment := parent
    in
    move_to_parent ();
    Cursor.make
      ~pos:(fun () -> !position)
      ~current:(fun () ->
        let buffer = !segment.buffer in
        let i = !index in
        {
          Cursor.id = Int_buffer.get buffer (i - 4);
          start = Int_buffer.get buffer (i - 3);
          end_ = Int_buffer.get buffer (i - 2);
          size = Int_buffer.get buffer (i - 1);
        })
      ~next:(fun () ->
        index := !index - 4;
        position := !position - 4;
        move_to_parent ())
      ~fork:(fun () -> cursor !segment !index !position)
  in
  cursor t.output (buffer_length t) (buffer_end t)

let emit_context t hash =
  let top = buffer_length t in
  if top = 0 || Int_buffer.get t.output.buffer (top - 1) <> -3 then
    store_node ~must_sink:true t hash t.reduce_pos t.reduce_pos (-3)

let emit_look_ahead t =
  let top = buffer_length t in
  if top = 0 || Int_buffer.get t.output.buffer (top - 1) <> -4 then
    append_node t t.look_ahead t.pos t.pos (-4)

let update_context t current value =
  if value != current.value then (
    let next = make_context current.tracker value in
    if next.hash <> current.hash then emit_context t current.hash;
    t.current_context <- Some next)

let shift_context t term start =
  match t.current_context with
  | Some ({ tracker = { shift = Some shift; _ }; _ } as current) ->
      Token.Input_stream.reset t.env.stream start;
      update_context t current (shift current.value term t t.env.stream)
  | _ -> ()

let reduce_context t term start =
  match t.current_context with
  | Some ({ tracker = { reduce = Some reduce; _ }; _ } as current) ->
      Token.Input_stream.reset t.env.stream start;
      update_context t current (reduce current.value term t t.env.stream)
  | _ -> ()

let set_look_ahead t look_ahead =
  if look_ahead <= t.look_ahead then false
  else (
    emit_look_ahead t;
    t.look_ahead <- look_ahead;
    true)

let close t =
  if strict_context t then emit_context t (context_hash t);
  if t.look_ahead > 0 then emit_look_ahead t

let use_node t tree next start =
  let index = t.env.store_reused tree in
  let end_ = start + Tree.length tree in
  t.reduce_pos <- end_;
  t.pos <- end_;
  push_state t next start;
  append_node t index start end_ (-1);
  match t.current_context with
  | Some ({ tracker = { reuse = Some reuse; _ }; _ } as current) ->
      Token.Input_stream.reset t.env.stream start;
      update_context t current (reuse current.value tree t t.env.stream)
  | _ -> ()

let has_flag flags flag = flags land flag <> 0
let action_value action = action land Constants.value_mask
let reduce_depth action = action asr Constants.reduce_depth_shift

let frame_state t index =
  if index >= 0 && index < depth t then Int_buffer.get t.frames index else -1

let reduce t action =
  let depth_to_pop = reduce_depth action and term = action_value action in
  let tables = t.env.tables in
  let look_ahead_record =
    t.reduce_pos < t.pos - Constants.lookahead_margin && set_look_ahead t t.pos
  in
  t.score <- t.score + Tables.dynamic_precedence tables term;
  let regular = term < Tables.min_repeat_term tables in
  if depth_to_pop = 0 then (
    if regular && t.reduce_pos < t.pos then t.reduce_pos <- t.pos;
    push_state t (Tables.get_goto ~loose:true tables t.state term) t.reduce_pos;
    if regular then
      store_node ~must_sink:true t term t.reduce_pos t.reduce_pos
        (if look_ahead_record then 8 else 4);
    reduce_context t term t.reduce_pos)
  else
    let stay = has_flag action Constants.stay_flag in
    (* A skipped expression has two extra frames. One holds the state that
       must be restored, and the other is the expression's dummy parent. *)
    let base = depth t - ((depth_to_pop - 1) * 3) - if stay then 6 else 0 in
    let start =
      if base = 0 then t.env.start_pos else Int_buffer.get t.frames (base - 2)
    in
    if regular && start = t.reduce_pos && t.reduce_pos < t.pos then
      t.reduce_pos <- t.pos;
    let size = t.reduce_pos - start in
    if
      size >= 2000
      && (term > Tables.max_node tables
         || not (Node_type.is_anonymous (Node_set.get t.env.node_set term)))
    then t.env.big_reduction start size;
    (if regular || has_flag action Constants.repeat_flag then
       let base = if base = 0 then 0 else Int_buffer.get t.frames (base - 1) in
       let end_ =
         if Tables.state_flag tables t.state Constants.skipped then t.pos
         else t.reduce_pos
       in
       store_node ~must_sink:true t term start end_ (buffer_end t - base + 4));
    t.state <-
      (if stay then Int_buffer.get t.frames base
       else Tables.get_goto ~loose:true tables (frame_state t (base - 3)) term);
    t.frames.length <- base;
    reduce_context t term start

let shift t action term start end_ =
  if has_flag action Constants.goto_flag then
    push_state t (action_value action) t.pos
  else (
    t.pos <- end_;
    let is_node = term <= Tables.max_node t.env.tables in
    if not (has_flag action Constants.stay_flag) then (
      let skipped = Tables.state_flag t.env.tables action Constants.skipped in
      if (not skipped) && (end_ > start || is_node) then t.reduce_pos <- end_;
      push_state t action (if skipped then start else min start t.reduce_pos));
    shift_context t term start;
    if is_node then append_node t term start end_ 4)

let apply t action term start end_ =
  if has_flag action Constants.reduce_flag then reduce t action
  else shift t action term start end_

let can_shift t term =
  let tables = t.env.tables and initial_depth = depth t in
  let rec simulate state base extra =
    let default_reduce = Tables.default_reduce tables state in
    let action =
      if default_reduce <> 0 then default_reduce
      else Tables.has_action tables state term
    in
    if action = 0 then false
    else if not (has_flag action Constants.reduce_flag) then true
    else
      let depth = reduce_depth action in
      let base, extra =
        if depth = 0 then (
          (* The simulated cursor may have moved back after a reduction.
             Upstream still appends empty-reduction frames after the
             physical source frames. Store just the added state slots. *)
          let extra =
            match extra with
            | Some extra -> extra
            | None -> Int_buffer.create ()
          in
          Int_buffer.reserve extra (extra.length + 1);
          Int_buffer.set extra extra.length state;
          extra.length <- extra.length + 1;
          (base + 3, Some extra))
        else (base - ((depth - 1) * 3), extra)
      in
      let index = base - 3 in
      let from_state =
        match extra with
        | Some extra when index >= initial_depth ->
            Int_buffer.get extra ((index - initial_depth) / 3)
        | _ -> frame_state t index
      in
      simulate
        (Tables.get_goto ~loose:true tables from_state (action_value action))
        base extra
  in
  simulate t.state initial_depth None

module Recover = struct
  let insert = 200
  let delete = 190
  let reduce = 100
  let max_next = 4
  let max_insert_depth = 300
  let dampen_insert_depth = 120
end

let recover_by_delete t term end_ =
  let is_node = term <= Tables.max_node t.env.tables in
  if is_node then store_node t term t.pos end_ 4;
  store_node t Constants.err t.pos end_ (if is_node then 8 else 4);
  t.pos <- end_;
  t.reduce_pos <- end_;
  t.score <- t.score - Recover.delete

let choose_insertions t next states =
  let rec promising count acc = function
    | _ when count = Recover.max_next -> (count, acc)
    | [] -> (count, acc)
    | ((_, state) as entry) :: rest ->
        if state <> t.state && Tables.has_action t.env.tables state next <> 0
        then promising (count + 1) (entry :: acc) rest
        else promising count acc rest
  in
  let rec fallback count acc = function
    | _ when count = Recover.max_next -> List.rev acc
    | [] -> List.rev acc
    | ((_, state) as entry) :: rest ->
        if List.exists (fun (_, best_state) -> state = best_state) acc then
          fallback count acc rest
        else fallback (count + 1) (entry :: acc) rest
  in
  let count, best = promising 0 [] states in
  if depth t < Recover.dampen_insert_depth then fallback count best states
  else List.rev best

let recover_by_insert t next =
  if depth t >= Recover.max_insert_depth then []
  else
    let states = Tables.next_states t.env.tables t.state in
    let states =
      if
        depth t >= Recover.dampen_insert_depth
        || List.compare_length_with states Recover.max_next > 0
      then choose_insertions t next states
      else states
    in
    let rec insert count acc = function
      | _ when count = Recover.max_next -> List.rev acc
      | [] -> List.rev acc
      | (term, state) :: rest ->
          if state = t.state then insert count acc rest
          else
            let stack = split t in
            push_state stack state t.pos;
            store_node ~must_sink:true stack Constants.err t.pos t.pos 4;
            shift_context stack term t.pos;
            stack.reduce_pos <- t.pos;
            stack.score <- stack.score - Recover.insert;
            insert (count + 1) (stack :: acc) rest
    in
    insert 0 [] states

let valid_reduction_target t depth term =
  let index = t.frames.length - (depth * 3) in
  index >= 0 && Tables.get_goto t.env.tables (frame_state t index) term >= 0

let find_forced_reduction t =
  let seen = Hashtbl.create 8 in
  let rec explore state depth =
    if Hashtbl.mem seen state then None
    else (
      Hashtbl.add seen state ();
      Tables.all_actions t.env.tables state (fun action ->
          if has_flag action (Constants.stay_flag lor Constants.goto_flag) then
            None
          else if has_flag action Constants.reduce_flag then
            let remaining = reduce_depth action - depth in
            let term = action_value action in
            if remaining > 1 && valid_reduction_target t remaining term then
              Some
                ((remaining lsl Constants.reduce_depth_shift)
                lor Constants.reduce_flag lor term)
            else None
          else explore action (depth + 1)))
  in
  explore t.state 0

let force_reduce t =
  let tables = t.env.tables in
  let action = Tables.forced_reduce tables t.state in
  if not (has_flag action Constants.reduce_flag) then false
  else
    let valid = Tables.valid_action tables t.state action in
    let action =
      if
        valid
        || valid_reduction_target t (reduce_depth action) (action_value action)
      then Some action
      else find_forced_reduction t
    in
    match action with
    | None -> false
    | Some action ->
        if not valid then (
          store_node ~must_sink:true t Constants.err t.pos t.pos 4;
          t.score <- t.score - Recover.reduce);
        t.reduce_pos <- t.pos;
        reduce t action;
        true

let force_all t =
  let rec loop () =
    if not (Tables.state_flag t.env.tables t.state Constants.accepting) then
      if force_reduce t then loop ()
      else store_node ~must_sink:true t Constants.err t.pos t.pos 4
  in
  loop ();
  t

let dead_end t =
  depth t = 3
  && Tables.no_actions t.env.tables t.state
  && Tables.default_reduce t.env.tables t.state = 0

let restart t =
  store_node ~must_sink:true t Constants.err t.pos t.pos 4;
  t.state <- Int_buffer.get t.frames 0;
  t.frames.length <- 0

let same_state t other =
  let length = depth t in
  let rec equal_frames i =
    i = length
    || Int_buffer.get t.frames i = Int_buffer.get other.frames i
       && equal_frames (i + 3)
  in
  t.state = other.state && length = depth other && equal_frames 0

module Internal = struct
  let start = start
  let state t = t.state
  let reduce_pos t = t.reduce_pos
  let pos = pos
  let score t = t.score
  let depth = depth
  let buffer_length = buffer_length
  let last_frame_start = last_frame_start
  let buffer_last_end = buffer_last_end
  let context_hash = context_hash
  let strict_context = strict_context
  let set_look_ahead = set_look_ahead
  let reduce = reduce
  let apply = apply
  let use_node = use_node
  let split = split
  let force_reduce = force_reduce
  let force_all = force_all
  let close = close
  let dead_end = dead_end
  let restart = restart
  let same_state = same_state
  let recover_by_delete = recover_by_delete
  let recover_by_insert = recover_by_insert
  let buffer_cursor = buffer_cursor
end
