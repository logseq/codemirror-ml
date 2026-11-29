(* Ported from CodeMirror view 6.44.2, src/bidi.ts and the isolate sweep
   in src/extension.ts (MIT, Marijn Haverbeke and contributors). *)

module State = Codemirror_ml_state
module Range = State.Selection_range
module Utf16 = State.Utf16
open Bidi_data

type direction = Ltr | Rtl
type span = { from : int; to_ : int; level : int }

type isolate = {
  from : int;
  to_ : int;
  direction : direction;
  inner : isolate list;
}

type isolate_direction = Explicit of direction | Auto

let base_level = function Ltr -> 0 | Rtl -> 1
let direction_of_level level = if level land 1 = 0 then Ltr else Rtl
let direction_of_span span = direction_of_level span.level

let span_side span ~end_ dir =
  if direction_of_span span = dir = end_ then span.to_ else span.from

let span_forward span forward dir = forward = (direction_of_span span = dir)

let find_span (order : span array) ~index ~level ~assoc =
  let level = Option.value level ~default:(-1) in
  let rec scan i best =
    if i = Array.length order then
      if best < 0 then invalid_arg "Bidi.find_span: index out of range"
      else best
    else
      let span = order.(i) in
      if span.from > index || span.to_ < index then scan (i + 1) best
      else if level = span.level then i
      else
        let prefer =
          best < 0
          ||
          if assoc < 0 then span.from < index
          else if assoc > 0 then span.to_ > index
          else order.(best).level > span.level
        in
        scan (i + 1) (if prefer then i else best)
  in
  scan 0 (-1)

let rec isolates_equal left right =
  left == right
  ||
  match (left, right) with
  | a :: rest_a, b :: rest_b ->
      a.from = b.from && a.to_ = b.to_ && a.direction = b.direction
      && isolates_equal a.inner b.inner
      && isolates_equal rest_a rest_b
  | _ -> false

let auto_direction text ~from ~to_ =
  let rec scan i =
    if i >= to_ then None
    else
      match classify (Utf16.get text i) with
      | L -> Some Ltr
      | R | AL -> Some Rtl
      | _ -> scan (i + 1)
  in
  scan from

type unresolved = {
  start : int;
  mutable stop : int;
  dir : isolate_direction;
  mutable children : unresolved list;
}

let isolates_of_spans (line : State.Text.line) ~iter =
  let root = { start = 0; stop = 0; dir = Auto; children = [] } in
  let rec add parent from to_ open_count = function
    | [] -> ()
    | dir :: rest ->
        let child =
          match parent.children with
          | head :: _ when open_count > 0 && head.stop = from && head.dir = dir
            ->
              head.stop <- to_;
              head
          | _ ->
              let child = { start = from; stop = to_; dir; children = [] } in
              parent.children <- child :: parent.children;
              child
        in
        add child from to_ (open_count - 1) rest
  in
  iter (fun ~from ~to_ active ~open_count ->
      if from < to_ then
        add root (from - line.from) (to_ - line.from) open_count
          (List.rev active));
  let rec resolve isolate =
    let children = List.rev isolate.children in
    let rec scan from children =
      let to_ =
        match children with [] -> isolate.stop | next :: _ -> next.start
      in
      match (auto_direction line.text ~from ~to_, children) with
      | Some dir, _ -> dir
      | None, next :: rest -> scan next.stop rest
      | None, [] -> Ltr
    in
    let direction =
      match isolate.dir with
      | Explicit dir -> dir
      | Auto -> scan isolate.start children
    in
    {
      from = isolate.start;
      to_ = isolate.stop;
      direction;
      inner = List.map resolve children;
    }
  in
  List.rev_map resolve root.children

let segment_from isolates from i = if i = 0 then from else isolates.(i - 1).to_

let segment_to isolates to_ i =
  if i = Array.length isolates then to_ else isolates.(i).from

let is_strong = function L | R | AL -> true | _ -> false

(* Normalize weak types (W1 through W7). An isolate interrupts the weak
   type context even though bracket and neutral resolution can cross it. *)
let compute_char_types text types from to_ isolates outer =
  for segment = 0 to Array.length isolates do
    let start = segment_from isolates from segment in
    let stop = segment_to isolates to_ segment in
    let previous_type = if segment = 0 then outer else NI in
    let prev = ref previous_type and strong = ref previous_type in
    for i = start to stop - 1 do
      let t =
        match classify (Utf16.get text i) with
        | NSM -> !prev
        | EN when !strong = AL -> AN
        | t -> t
      in
      types.(i) <- (if t = AL then R else t);
      if is_strong t then strong := t;
      prev := t
    done;
    prev := previous_type;
    strong := previous_type;
    let i = ref start in
    while !i < stop do
      let t =
        match types.(!i) with
        | CS
          when !i + 1 < stop
               && (!prev = EN || !prev = AN)
               && !prev = types.(!i + 1) ->
            types.(!i) <- !prev;
            !prev
        | CS ->
            types.(!i) <- NI;
            CS
        | ET ->
            let end_ = ref (!i + 1) in
            while !end_ < stop && types.(!end_) = ET do
              incr end_
            done;
            let replacement =
              if (!i <> 0 && !prev = EN) || (!end_ < to_ && types.(!end_) = EN)
              then if !strong = L then L else EN
              else NI
            in
            Array.fill types !i (!end_ - !i) replacement;
            i := !end_ - 1;
            ET
        | EN when !strong = L ->
            types.(!i) <- L;
            EN
        | t -> t
      in
      if is_strong t then strong := t;
      prev := t;
      incr i
    done
  done

type bracket_stack = { entries : int array; mutable high_water : int }

let opposite_before = 1
let embed_inside = 2
let opposite_inside = 4
let max_bracket_depth = 63

(* N0: bracket triples store the start index, matching closing code unit,
   and the directional context seen before and inside the pair. *)
let process_bracket_pairs text types from to_ isolates outer stack =
  let opposite = if outer = L then R else L in
  let depth = ref 0 and context = ref 0 in
  let entries = stack.entries in
  let rec close closing i entry =
    if entry >= 0 then (
      if entries.(entry + 1) <> closing then close closing i (entry - 3)
      else
        let flags = entries.(entry + 2) in
        if flags land embed_inside <> 0 || flags land opposite_inside <> 0 then (
          let t =
            if flags land embed_inside = 0 && flags land opposite_before <> 0
            then opposite
            else outer
          in
          types.(i) <- t;
          types.(entries.(entry)) <- t);
        depth := entry)
  in
  let rec record_strong embed entry =
    if entry >= 0 then
      let at = entry + 2 in
      let flag = if embed then embed_inside else opposite_inside in
      let flags = entries.(at) in
      if flags land (embed_inside lor flag) = 0 then (
        entries.(at) <- flags lor flag;
        record_strong embed (entry - 3))
  in
  for segment = 0 to Array.length isolates do
    let stop = segment_to isolates to_ segment in
    let rec scan i =
      if i < stop then
        match Utf16.get text i with
        | (0x28 | 0x5b | 0x7b) as opening ->
            if stack.high_water < max_bracket_depth * 3 then (
              entries.(!depth) <- i;
              entries.(!depth + 1) <-
                (if opening = 0x28 then 0x29 else opening + 2);
              entries.(!depth + 2) <- !context;
              depth := !depth + 3;
              stack.high_water <- max stack.high_water !depth;
              scan (i + 1))
        | (0x29 | 0x5d | 0x7d) as closing ->
            close closing i (!depth - 3);
            scan (i + 1)
        | _ ->
            let t = types.(i) in
            if t = R || t = L then (
              let embed = t = outer in
              context := if embed then 0 else opposite_before;
              record_strong embed (!depth - 3));
            scan (i + 1)
    in
    scan (segment_from isolates from segment)
  done

(* N1 and N2: find neutral runs across isolate boundaries. The reverse
   write pass follows CodeMirror's one-boundary-per-step traversal. *)
let process_neutrals types from to_ isolates outer =
  let count = Array.length isolates in
  let rec neutral_end i segment stop =
    if i = stop then
      if segment = count then (i, segment, stop)
      else
        neutral_end isolates.(segment).to_ (segment + 1)
          (segment_to isolates to_ (segment + 1))
    else if types.(i) = NI then neutral_end (i + 1) segment stop
    else (i, segment, stop)
  in
  let rec replace i segment start low t =
    if i > low then
      if i = start then (
        let segment = segment - 1 in
        let i = isolates.(segment).from - 1 in
        types.(i) <- t;
        replace i segment (segment_from isolates from segment) low t)
      else (
        types.(i - 1) <- t;
        replace (i - 1) segment start low t)
  in
  let rec scan i segment stop prev =
    if i = stop then (
      if segment < count then
        scan isolates.(segment).to_ (segment + 1)
          (segment_to isolates to_ (segment + 1))
          prev)
    else
      match types.(i) with
      | NI ->
          let end_, end_segment, stop = neutral_end (i + 1) segment stop in
          let before_l = prev = L in
          let after_l = (if end_ < to_ then types.(end_) else outer) = L in
          let t =
            if before_l = after_l then if before_l then L else R else outer
          in
          replace end_ end_segment (segment_from isolates from end_segment) i t;
          scan end_ end_segment stop prev
      | t -> scan (i + 1) segment stop t
  in
  scan from 0 (segment_to isolates to_ 0) outer

let strong_at_level level = if level land 1 = 0 then L else R

type computation = {
  text : Utf16.t;
  types : char_type array;
  brackets : bracket_stack;
  sorted_reverse_runs : bool;
}

exception Stalled_order

let rec emit_spans context from to_ level base isolates order =
  let types = context.types in
  let own_type = strong_at_level level in
  let reverse = level land 1 <> base land 1 in
  let step = if reverse then -1 else 1 in
  let start, stop = if reverse then (to_, from) else (from, to_) in
  let leading (iso : isolate) = if reverse then iso.to_ else iso.from in
  let trailing (iso : isolate) = if reverse then iso.from else iso.to_ in
  let type_at pos = types.(if reverse then pos - 1 else pos) in
  let before (a : int) b = if reverse then a > b else a < b in
  let within i = i >= 0 && i < Array.length isolates in
  let at_isolate pos i = within i && pos = leading isolates.(i) in
  let emit from to_ level =
    if before from to_ then
      order := { from = min from to_; to_ = max from to_; level } :: !order
  in
  let rec opposite_after pos i =
    if pos = stop then -1
    else if at_isolate pos i then
      opposite_after (trailing isolates.(i)) (i + step)
    else if type_at pos <> own_type then pos
    else -1
  in
  let rec emit_runs pos i =
    if before pos stop then (
      let next =
        if (not (within i)) || before pos (leading isolates.(i)) then
          type_at pos
        else own_type
      in
      let same = next = own_type and number = next = AN in
      let recurse = (not same) && own_type = L in
      let local_level = if same then level else level + 1 in
      let rec scan at i run_start nested continuation =
        if at_isolate at i then
          if number then (at, i, run_start, nested)
          else
            let iso = isolates.(i) and next_i = i + step in
            (* Adjacent isolates share the same lookahead in an opposite run. *)
            let continuation =
              if same || (continuation >= 0 && before at continuation) then
                continuation
              else opposite_after (trailing iso) next_i
            in
            if (not same) && continuation < 0 then
              (at, (if reverse then next_i else i), run_start, nested)
            else if recurse then
              scan (trailing iso) next_i run_start (iso :: nested) continuation
            else (
              emit run_start (leading iso) local_level;
              let iso_level =
                if iso.direction = direction_of_level local_level then level
                else level + 1
              in
              compute_section context iso_level base iso.inner iso.from iso.to_
                order;
              scan (trailing iso) next_i (trailing iso) nested continuation)
        else if at = stop || type_at at = own_type <> same then
          (at, i, run_start, nested)
        else scan (at + step) i run_start nested continuation
      in
      let end_, next_i, run_start, nested = scan pos i pos [] (-1) in
      if end_ = pos && next_i = i then raise Stalled_order;
      if recurse then
        let nested =
          if reverse && context.sorted_reverse_runs then nested
          else List.rev nested
        in
        emit_spans context (min run_start end_) (max run_start end_) (level + 1)
          base (Array.of_list nested) order
      else emit run_start end_ local_level;
      emit_runs end_ next_i)
  in
  emit_runs start (if reverse then Array.length isolates - 1 else 0)

and compute_section context level base isolates from to_ order =
  let { text; types; brackets; _ } = context in
  let isolates = Array.of_list isolates in
  let outer = strong_at_level level in
  compute_char_types text types from to_ isolates outer;
  process_bracket_pairs text types from to_ isolates outer brackets;
  process_neutrals types from to_ isolates outer;
  emit_spans context from to_ level base isolates order

let max_bidi_line = 4096
let trivial_order length = [| { from = 0; to_ = length; level = 0 } |]

let compute_order line direction isolates =
  let length = Utf16.length line and level = base_level direction in
  let rec has_bidi i =
    i < length && (may_be_bidi (Utf16.get line i) || has_bidi (i + 1))
  in
  if length = 0 then [| { from = 0; to_ = 0; level } |]
  else if direction = Ltr && isolates = [] && not (has_bidi 0) then
    trivial_order length
  else
    let compute sorted_reverse_runs =
      let types = Array.make length NI in
      let brackets =
        {
          entries = Array.make (min max_bracket_depth length * 3) 0;
          high_water = 0;
        }
      in
      let order = ref [] in
      let context = { text = line; types; brackets; sorted_reverse_runs } in
      compute_section context level level isolates 0 length order;
      Array.of_list (List.rev !order)
    in
    (* Upstream passes isolates in encounter order during reverse recursion.
       This can strand an isolate behind the cursor of the next forward run,
       where the scan cannot advance. Retry with logical isolate ordering. *)
    try compute false with Stalled_order -> compute true

let move_visually (line : State.Text.line) order dir ~start ~forward =
  let head = Range.head start and assoc = Range.assoc start in
  if
    line.from = line.to_
    || (head = line.from && assoc < 0 && not forward)
    || (head = line.to_ && assoc > 0 && forward)
  then None
  else
    let count = Array.length order in
    let start_index, span_index =
      if head = line.from && assoc < 0 then
        (span_side order.(0) ~end_:false dir, 0)
      else if head = line.to_ && assoc > 0 then
        (span_side order.(count - 1) ~end_:true dir, count - 1)
      else
        let index = head - line.from in
        (index, find_span order ~index ~level:(Range.bidi_level start) ~assoc)
    in
    let step = if forward then 1 else -1 in
    let start_index, span_index =
      if start_index = span_side order.(span_index) ~end_:forward dir then
        let next = span_index + step in
        if next < 0 || next >= count then (start_index, next)
        else (span_side order.(next) ~end_:(not forward) dir, next)
      else (start_index, span_index)
    in
    if span_index < 0 || span_index >= count then None
    else
      let span = order.(span_index) in
      let span_end = span_side span ~end_:forward dir in
      let logical_forward = span_forward span forward dir in
      let next =
        State.Grapheme.find_cluster_break line.text ~forward:logical_forward
          start_index
      in
      let next =
        if next < span.from || next > span.to_ then span_end else next
      in
      let moved =
        Utf16.sub line.text (min start_index next) (abs (next - start_index))
      in
      let next_span = span_index + step in
      let cursor =
        if next = span_end && (next_span < 0 || next_span >= count) then
          if forward then Range.cursor ~assoc:1 line.to_
          else Range.cursor ~assoc:(-1) line.from
        else if
          next = span_end
          && (order.(next_span).level + if forward then 0 else 1) < span.level
        then
          let span = order.(next_span) in
          Range.cursor
            ~assoc:(if span_forward span forward dir then 1 else -1)
            ~bidi_level:span.level
            (line.from + span_side span ~end_:(not forward) dir)
        else
          Range.cursor
            ~assoc:(if logical_forward then -1 else 1)
            ~bidi_level:span.level (line.from + next)
      in
      Some (cursor, moved)
