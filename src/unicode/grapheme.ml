(* Ported from @marijn/find-cluster-break 1.0.4, src/index.js
   (098961685c964055851434a40cbffb815057cc06). See LICENSE.upstream. *)

let is_extending_char = Cluster_extend.mem
let is_regional_indicator code = code >= 0x1f1e6 && code <= 0x1f1ff
let zwj = 0x200d

let point_start text index =
  if
    index > 0
    && Packed_utf16.is_low (Packed_utf16.unit_at text index)
    && Packed_utf16.is_high (Packed_utf16.unit_at text (index - 1))
  then index - 1
  else index

let rec first_indicator text (cached : Packed_utf16.indicator_run option) index
    =
  if index < 0 then index + 2
  else
    match cached with
    | Some run
      when index >= run.first && index <= run.last
           && (index - run.first) mod 2 = 0 ->
        run.first
    | _ ->
        if is_regional_indicator (Packed_utf16.point_at text index) then
          first_indicator text cached (index - 2)
        else index + 2

let odd_preceding_indicators (text : Packed_utf16.t) pos =
  (* One contiguous, aligned RI range per view. A new slice starts with an
     empty cache because its left boundary can change the pairing parity. *)
  let cached = Atomic.get text.indicator_run in
  let start = first_indicator text cached (pos - 2) in
  (match cached with
  | Some run when run.first = start && run.last >= pos -> ()
  | _ -> Atomic.set text.indicator_run (Some { first = start; last = pos }));
  (pos - start) mod 4 = 2

let joins text ~include_extending prev next pos =
  prev = zwj || next = zwj
  || (include_extending && is_extending_char next)
  || (is_regional_indicator next && odd_preceding_indicators text pos)

let rec advance text ~include_extending length prev pos =
  if pos >= length then pos
  else
    let next = Packed_utf16.point_at text pos in
    if joins text ~include_extending prev next pos then
      advance text ~include_extending length next
        (pos + Utf16.code_point_size next)
    else pos

let next_cluster_break text ~include_extending pos =
  let length = Utf16.length text in
  if pos = length then pos
  else if pos < 0 && include_extending then
    (* Upstream's extender comparison treats an out-of-bounds charCodeAt
       (NaN) as extending. Skip the entire run of those two-unit reads. *)
    advance text ~include_extending length (-1) (pos land 1)
  else if pos < -2 then pos + 2
  else if pos < 0 then advance text ~include_extending length (-1) (pos + 2)
  else if pos > length then (
    if pos > max_int - 2 then
      invalid_arg "Grapheme.find_cluster_break: overflow";
    pos + 2)
  else
    let start = point_start text pos in
    let first = Packed_utf16.point_at text start in
    advance text ~include_extending length first
      (start + Utf16.code_point_size first)

let rec previous text ~include_extending boundary =
  if boundary = 0 then 0
  else
    let before = point_start text (boundary - 1) in
    let prev = Packed_utf16.point_at text before in
    let next = Packed_utf16.point_at text boundary in
    if joins text ~include_extending prev next boundary then
      previous text ~include_extending before
    else boundary

let find_cluster_break ?(forward = true) ?(include_extending = true) text pos =
  if forward then next_cluster_break text ~include_extending pos
  else
    let length = Utf16.length text in
    (* The upstream backward probe at [pos - 2] can only return [pos - 1]
       or a value >= [pos]. A candidate [pos - 1] succeeds precisely when
       it is a code-point boundary with no joining rule across it. *)
    if pos > length then length
    else if pos <= 1 then 0
    else previous text ~include_extending (point_start text (pos - 1))
