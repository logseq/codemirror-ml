(* Ported from @lezer/lr 1.4.13 src/token.ts (MIT).
   Copyright (C) 2018 by Marijn Haverbeke and others. *)

open Lezer_common

module Cached = struct
  type t = {
    mutable start : int;
    mutable value : int;
    mutable end_ : int;
    mutable extended : int;
    mutable look_ahead : int;
    mutable mask : int;
    mutable context : int;
  }

  let create () =
    {
      start = -1;
      value = -1;
      end_ = -1;
      extended = -1;
      look_ahead = 0;
      mask = 0;
      context = 0;
    }
end

module Input_stream = struct
  module Text = Input.Text

  type t = {
    input : Input.t;
    ranges : Range.t array;
    last_range : int;
    end_ : int;
    dummy_token : Cached.t;
    mutable token : Cached.t;
    mutable pos : int;
    mutable next : int;
    mutable range_index : int;
    mutable range : Range.t;
    mutable chunk : Text.t;
    mutable chunk_pos : int;
    mutable chunk_off : int;
    mutable backup : Text.t;
    mutable backup_pos : int;
  }

  type assoc = Before | After

  let empty = Text.of_code_units [||]
  let end_ stream = stream.end_
  let pos stream = stream.pos
  let next stream = stream.next

  let select_range stream index =
    stream.range_index <- index;
    stream.range <- stream.ranges.(index)

  let load_chunk stream pos (range : Range.t) =
    let chunk = Input.chunk stream.input ~from:pos in
    let count = range.to_ - pos in
    if Text.length chunk > count then Text.slice chunk ~from:0 ~to_:count
    else chunk

  let contains text start pos = pos >= start && pos - start < Text.length text

  let read_next stream =
    if stream.chunk_off >= Text.length stream.chunk then (
      let old_chunk = stream.chunk and old_pos = stream.chunk_pos in
      if contains stream.backup stream.backup_pos stream.pos then (
        stream.chunk <- stream.backup;
        stream.chunk_pos <- stream.backup_pos;
        stream.chunk_off <- stream.pos - stream.chunk_pos)
      else (
        stream.chunk <- load_chunk stream stream.pos stream.range;
        stream.chunk_pos <- stream.pos;
        stream.chunk_off <- 0);
      stream.backup <- old_chunk;
      stream.backup_pos <- old_pos);
    stream.next <-
      (if stream.chunk_off = Text.length stream.chunk then -1
       else Text.get stream.chunk stream.chunk_off);
    stream.next

  let create input (ranges : Range.t array) =
    let last_range = Array.length ranges - 1 in
    if last_range < 0 then invalid_arg "Input_stream.create: no ranges";
    let range = ranges.(0) in
    let pos = range.from in
    let end_ = ranges.(last_range).to_ in
    let dummy_token = Cached.create () in
    let stream =
      {
        input;
        ranges;
        last_range;
        end_;
        dummy_token;
        token = dummy_token;
        pos;
        next = -1;
        range_index = 0;
        range;
        chunk = empty;
        chunk_pos = pos;
        chunk_off = 0;
        backup = empty;
        backup_pos = 0;
      }
    in
    if pos < range.to_ then ignore (read_next stream);
    stream

  let rec resolve_before stream pos index (range : Range.t) =
    if pos >= range.from then pos
    else if index = 0 then -1
    else
      let previous = stream.ranges.(index - 1) in
      resolve_before stream
        (pos - (range.from - previous.to_))
        (index - 1) previous

  let rec resolve_after stream assoc pos index (range : Range.t) =
    if pos < range.to_ || (pos = range.to_ && assoc = Before) then pos
    else if index = stream.last_range then -1
    else
      let next = stream.ranges.(index + 1) in
      resolve_after stream assoc
        (pos + (next.from - range.to_))
        (index + 1) next

  let resolve_offset stream offset assoc =
    let pos = stream.pos + offset in
    if pos < stream.range.from then
      resolve_before stream pos stream.range_index stream.range
    else resolve_after stream assoc pos stream.range_index stream.range

  let rec first_range_after ranges pos low high =
    if low >= high then low
    else
      let mid = low + ((high - low) / 2) in
      if Range.(ranges.(mid).to_) <= pos then
        first_range_after ranges pos (mid + 1) high
      else first_range_after ranges pos low mid

  let clip_pos stream pos =
    if pos >= stream.range.from && pos < stream.range.to_ then pos
    else
      let index =
        first_range_after stream.ranges pos 0 (stream.last_range + 1)
      in
      if index > stream.last_range then stream.end_
      else max pos stream.ranges.(index).from

  let record_lookahead stream pos =
    if pos >= stream.token.look_ahead then stream.token.look_ahead <- pos + 1

  let rec peek_range stream pos index (range : Range.t) =
    if pos < range.to_ then range
    else peek_range stream pos (index + 1) stream.ranges.(index + 1)

  let peek stream offset =
    let index = stream.chunk_off + offset in
    if index >= 0 && index < Text.length stream.chunk then (
      record_lookahead stream (stream.pos + offset);
      Text.get stream.chunk index)
    else
      let pos = resolve_offset stream offset After in
      if pos < 0 then -1
      else (
        if not (contains stream.backup stream.backup_pos pos) then (
          let range = peek_range stream pos stream.range_index stream.range in
          stream.backup <- load_chunk stream pos range;
          stream.backup_pos <- pos);
        record_lookahead stream pos;
        Text.get stream.backup (pos - stream.backup_pos))

  let accept_token_to stream term pos =
    stream.token.value <- term;
    stream.token.end_ <- pos

  let accept_token ?(end_offset = 0) stream term =
    let pos =
      if end_offset = 0 then stream.pos
      else resolve_offset stream end_offset Before
    in
    if pos < 0 || pos < stream.token.start then
      invalid_arg "Input_stream.accept_token: token end out of bounds";
    accept_token_to stream term pos

  let set_done stream =
    stream.pos <- stream.end_;
    stream.chunk_pos <- stream.end_;
    select_range stream stream.last_range;
    stream.chunk <- empty;
    stream.chunk_off <- 0;
    stream.next <- -1;
    -1

  let rec advance_by stream count =
    let remaining = stream.range.to_ - stream.pos in
    if count < remaining then (
      stream.pos <- stream.pos + count;
      record_lookahead stream stream.pos;
      read_next stream)
    else if stream.range_index = stream.last_range then set_done stream
    else (
      select_range stream (stream.range_index + 1);
      stream.pos <- stream.range.from;
      advance_by stream (count - remaining))

  let advance ?(count = 1) stream =
    stream.chunk_off <- stream.chunk_off + count;
    advance_by stream count

  let rec seek_before stream pos =
    if pos < stream.range.from then (
      select_range stream (stream.range_index - 1);
      seek_before stream pos)

  let rec seek_after stream pos =
    if pos >= stream.range.to_ then (
      select_range stream (stream.range_index + 1);
      seek_after stream pos)

  let reset ?token stream pos =
    (match token with
    | Some token ->
        stream.token <- token;
        token.start <- pos;
        token.look_ahead <- pos + 1;
        token.value <- -1;
        token.extended <- -1
    | None -> stream.token <- stream.dummy_token);
    if stream.pos <> pos then (
      stream.pos <- pos;
      if pos = stream.end_ then ignore (set_done stream)
      else (
        seek_before stream pos;
        seek_after stream pos;
        if contains stream.chunk stream.chunk_pos pos then
          stream.chunk_off <- pos - stream.chunk_pos
        else (
          stream.chunk <- empty;
          stream.chunk_off <- 0);
        ignore (read_next stream)))

  let rec read_length ranges last from to_ index length =
    if index > last then length
    else
      let range : Range.t = ranges.(index) in
      if range.from >= to_ then length
      else
        let count = min to_ range.to_ - max from range.from in
        read_length ranges last from to_ (index + 1) (length + count)

  let rec read_into stream units from to_ index offset =
    if index <= stream.last_range then
      let range = stream.ranges.(index) in
      if range.from < to_ then (
        let start = max from range.from and stop = min to_ range.to_ in
        let count = stop - start in
        (if count > 0 then
           let text = Input.read stream.input ~from:start ~to_:stop in
           for i = 0 to count - 1 do
             units.(offset + i) <- Text.get text i
           done);
        read_into stream units from to_ (index + 1) (offset + count))

  let read stream ~from ~to_ =
    if
      from >= stream.chunk_pos
      && to_ <= stream.chunk_pos + Text.length stream.chunk
    then
      Text.slice stream.chunk ~from:(from - stream.chunk_pos)
        ~to_:(to_ - stream.chunk_pos)
    else if
      from >= stream.backup_pos
      && to_ <= stream.backup_pos + Text.length stream.backup
    then
      Text.slice stream.backup ~from:(from - stream.backup_pos)
        ~to_:(to_ - stream.backup_pos)
    else if from >= stream.range.from && to_ <= stream.range.to_ then
      Input.read stream.input ~from ~to_
    else if from >= to_ then empty
    else
      let index =
        first_range_after stream.ranges from 0 (stream.last_range + 1)
      in
      if index > stream.last_range then empty
      else
        let range = stream.ranges.(index) in
        if to_ <= range.from then empty
        else if to_ <= range.to_ then
          Input.read stream.input ~from:(max from range.from) ~to_
        else
          (* Allocate once across ranges and preserve unpaired surrogates. *)
          let length =
            read_length stream.ranges stream.last_range from to_ index 0
          in
          let units = Array.make length 0 in
          read_into stream units from to_ index 0;
          Text.of_code_units units
end

module Words = Tables.Word16

type automaton = {
  data : Words.t;
  group_mask : int;
  precedence_data : Words.t;
  precedence : int;
}

type 'stack external_tokenizer = {
  scan : Input_stream.t -> 'stack -> unit;
  contextual : bool;
  fallback : bool;
  extend : bool;
}

type 'stack t =
  | Group of automaton
  | Local_group of automaton * int option
  | External of 'stack external_tokenizer

let external_ ?(contextual = false) ?(fallback = false) ?(extend = false) scan =
  External { scan; contextual; fallback; extend }

let group ~data ~id ~precedence_data ~precedence =
  Group { data; group_mask = 1 lsl id; precedence_data; precedence }

let local_group_from_words else_token precedence data =
  Local_group
    ({ data; group_mask = 1; precedence_data = data; precedence }, else_token)

let local_group_values ?else_token ~precedence values =
  local_group_from_words else_token precedence (Words.of_array values)

let local_group ?else_token ~precedence encoded =
  local_group_from_words else_token precedence (Words.of_encoded encoded)

let contextual = function External options -> options.contextual | _ -> false
let fallback = function External options -> options.fallback | _ -> false
let extend = function External options -> options.extend | _ -> false
let sequence_end = 0xffff

let rec precedence_index table term index =
  let entry = Words.get table index in
  if entry = sequence_end then -1
  else if entry = term then index
  else precedence_index table term (index + 1)

let overrides automaton term previous =
  let table = automaton.precedence_data and start = automaton.precedence in
  let prev_index = precedence_index table previous start in
  prev_index < 0 || precedence_index table term start < prev_index

(* Each state contains a reachable group mask, an accept-list end index,
   and an edge count. Accepts are (term, mask) pairs, followed by
   (inclusive start, exclusive end, destination state) edge triples. *)
let rec scan_accepts automaton allows stream previous index stop =
  if index < stop then
    let data = automaton.data in
    let term = Words.get data index in
    if
      Words.get data (index + 1) land automaton.group_mask <> 0
      && allows term
      && (previous = -1 || previous = term || overrides automaton term previous)
    then Input_stream.accept_token stream term
    else scan_accepts automaton allows stream previous (index + 2) stop

let rec edge_target data next start low high =
  if low >= high then -1
  else
    let mid = (low + high) lsr 1 in
    let edge = start + (mid * 3) in
    let from = Words.get data edge and limit = Words.get data (edge + 1) in
    let to_ = if limit = 0 then 0x10000 else limit in
    if next < from then edge_target data next start low mid
    else if next >= to_ then edge_target data next start (mid + 1) high
    else Words.get data (edge + 2)

let rec scan_state automaton allows stream state =
  let data = automaton.data in
  if
    state < Words.length data
    && Words.get data state land automaton.group_mask <> 0
  then (
    let accept_end = Words.get data (state + 1) in
    scan_accepts automaton allows stream stream.Input_stream.token.value
      (state + 3) accept_end;
    let next = Input_stream.next stream
    and edges = Words.get data (state + 2) in
    let last = accept_end + (edges * 3) - 3 in
    if next < 0 && edges > 0 && Words.get data last = sequence_end then
      scan_state automaton allows stream (Words.get data (last + 2))
    else
      let target = edge_target data next accept_end 0 edges in
      if target >= 0 then (
        ignore (Input_stream.advance stream);
        scan_state automaton allows stream target))

let rec scan_local automaton else_token allows stream token start skipped =
  let at_eof = Input_stream.next stream < 0 in
  let next_pos = Input_stream.resolve_offset stream 1 After in
  scan_state automaton allows stream 0;
  match else_token with
  | None -> ()
  | Some term ->
      let matched = token.Cached.value >= 0 in
      let skipped = if matched || at_eof then skipped else skipped + 1 in
      if (not matched) && next_pos >= 0 then (
        Input_stream.reset ~token stream next_pos;
        scan_local automaton else_token allows stream token start skipped)
      else if skipped > 0 then (
        Input_stream.reset ~token stream start;
        Input_stream.accept_token ~end_offset:skipped stream term)

let run tokenizer ~allows stream stack =
  match tokenizer with
  | Group automaton -> scan_state automaton allows stream 0
  | Local_group (automaton, else_token) ->
      scan_local automaton else_token allows stream stream.Input_stream.token
        (Input_stream.pos stream) 0
  | External options -> options.scan stream stack
