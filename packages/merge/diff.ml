(* Ported from @codemirror/merge 6.13.0, src/diff.ts.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others. See LICENSE. *)

type change = { from_a : int; to_a : int; from_b : int; to_b : int }

type config = {
  scan_limit : int;
  timeout : (int * (unit -> float)) option;
  override : (Utf16.t -> Utf16.t -> change list) option;
}

let config ?(scan_limit = 1_000_000_000) ?(timeout_ms = 0) ?now_ms ?override ()
    =
  let timeout =
    match (timeout_ms, now_ms) with
    | 0, _ -> None
    | _, None -> invalid_arg "Diff.config: timeout requires a clock"
    | _, Some now -> Some (timeout_ms, now)
  in
  let scan_limit = Int32.(to_int (shift_right (of_int scan_limit) 1)) in
  { scan_limit; timeout; override }

type result = { changes : change list; precise : bool }

let change from_a to_a from_b to_b = { from_a; to_a; from_b; to_b }

let offset ?offset_b range offset_a =
  let offset_b = Option.value offset_b ~default:offset_a in
  if offset_a = 0 && offset_b = 0 then range
  else
    change (range.from_a + offset_a) (range.to_a + offset_a)
      (range.from_b + offset_b) (range.to_b + offset_b)

let high_surrogate unit = unit >= 0xd800 && unit <= 0xdbff
let low_surrogate unit = unit >= 0xdc00 && unit <= 0xdfff
let code = Utf16.get
let length = Utf16.length

let valid_index text pos =
  pos <= 0
  || pos >= length text
  || not (high_surrogate (code text (pos - 1)) && low_surrogate (code text pos))

let equal_ranges a from_a b from_b count =
  let rec loop off =
    off = count
    || (code a (from_a + off) = code b (from_b + off) && loop (off + 1))
  in
  count >= 0 && from_a >= 0 && from_b >= 0
  && count <= length a - from_a
  && count <= length b - from_b
  && loop 0

let common_prefix a from_a to_a b from_b to_b =
  (* The cross-side offset check is observable in upstream diff shapes. *)
  if
    from_a >= to_a || from_b >= to_b || from_a = to_b
    || not (equal_ranges a from_a b from_b 1)
  then 0
  else
    let rec loop pos_a pos_b =
      if pos_a = to_a || pos_b = to_b then pos_a - from_a
      else if code a pos_a = code b pos_b then loop (pos_a + 1) (pos_b + 1)
      else pos_a - from_a - if valid_index a pos_a then 0 else 1
    in
    loop (from_a + 1) (from_b + 1)

let common_suffix a from_a to_a b from_b to_b =
  if
    from_a >= to_a || from_b >= to_b
    || not (equal_ranges a (to_a - 1) b (to_b - 1) 1)
  then 0
  else
    let rec loop pos_a pos_b =
      if pos_a = from_a || pos_b = from_b then to_a - pos_a
      else if code a (pos_a - 1) = code b (pos_b - 1) then
        loop (pos_a - 1) (pos_b - 1)
      else to_a - pos_a - if valid_index a pos_a then 0 else 1
    in
    loop (to_a - 1) (to_b - 1)

(* Search for all occurrences of a nonempty pattern, including overlapping
   ones. The callback returns false when only the first match is needed. *)
let iter_matches pattern start size text from_text to_text match_at =
  if size <= to_text - from_text then (
    let prefix = Array.make size 0 in
    let rec advance match_length unit =
      if code pattern (start + match_length) = unit then match_length + 1
      else if match_length = 0 then 0
      else advance prefix.(match_length - 1) unit
    in
    for i = 1 to size - 1 do
      prefix.(i) <- advance prefix.(i - 1) (code pattern (start + i))
    done;
    let rec search pos matched =
      if pos < to_text then
        let next = advance matched (code text pos) in
        if next < size then search (pos + 1) next
        else if match_at (pos + 1 - size) then
          search (pos + 1) prefix.(next - 1)
    in
    search from_text 0)

let first_match pattern start size text from_text to_text =
  let found = ref None in
  iter_matches pattern start size text from_text to_text (fun pos ->
      found := Some pos;
      false);
  !found

(* Index the common prefix of a pattern and each suffix of the search text.
   The Z algorithm reuses known matches in pattern + separator + text. *)
let index_extensions pattern_len pattern_at text_len text_at =
  let text_start = pattern_len + 1 in
  let len = text_start + text_len in
  let matches = Array.make len 0 in
  let unit_at pos =
    if pos < pattern_len then pattern_at pos
    else if pos = pattern_len then -1
    else text_at (pos - text_start)
  in
  let rec extend pos count =
    if
      count < pattern_len
      && pos + count < len
      && pattern_at count = unit_at (pos + count)
    then extend pos (count + 1)
    else count
  in
  let left = ref 0 and right = ref 0 in
  for pos = 1 to len - 1 do
    let known =
      if pos < !right then min (!right - pos) matches.(pos - !left) else 0
    in
    let count = extend pos known in
    matches.(pos) <- count;
    if pos + count > !right then (
      left := pos;
      right := pos + count)
  done;
  fun pos -> if pos = text_len then 0 else matches.(text_start + pos)

let find_match a from_a to_a b from_b to_b ~size ~min_size =
  (* A seed cannot match before the first occurrence of its opening unit.
     Reuse that search for consecutive seeds with the same opening unit. *)
  let opening_unit = ref (-1) and first_start = ref from_b in
  let start_in_b seed_start =
    let unit = code a seed_start in
    if unit <> !opening_unit then (
      let rec find pos =
        if pos = to_b || code b pos = unit then pos else find (pos + 1)
      in
      opening_unit := unit;
      first_start := find from_b);
    !first_start
  in
  let rec seeds size =
    if size < min_size || size = 0 then None
    else
      let best = ref None in
      let rec search start =
        let start = if valid_index a start then start else start + 1 in
        let stop = start + size in
        let stop =
          if valid_index a stop then stop
          else if stop = start + 1 then stop + 1
          else stop - 1
        in
        if stop < to_a then (
          let seed_length = stop - start in
          let text_len = to_b - from_b in
          let prefix_len = to_a - stop and suffix_len = start - from_a in
          let indexed_after =
            lazy
              (index_extensions prefix_len
                 (fun i -> code a (stop + i))
                 text_len
                 (fun i -> code b (from_b + i)))
          in
          let indexed_before =
            lazy
              (index_extensions suffix_len
                 (fun i -> code a (start - 1 - i))
                 text_len
                 (fun i -> code b (to_b - 1 - i)))
          in
          (* Extend sparse matches directly. Once extensions have scanned a
             full range's worth of units, index the remaining candidates. *)
          let scanned = ref 0 in
          let direct_limit = max (to_a - from_a) text_len in
          let extend found after_seed =
            if !scanned < direct_limit then (
              let after = common_prefix a stop to_a b after_seed to_b in
              let before = common_suffix a from_a start b from_b found in
              scanned := !scanned + after + before + 2;
              (before, after))
            else
              let after =
                if stop = to_b then 0
                else
                  let matched =
                    Lazy.force indexed_after (after_seed - from_b)
                  in
                  if
                    matched > 0
                    && matched < min prefix_len (to_b - after_seed)
                    && not (valid_index a (stop + matched))
                  then matched - 1
                  else matched
              in
              let before =
                let matched = Lazy.force indexed_before (to_b - found) in
                if
                  matched > 0
                  && matched < min suffix_len (found - from_b)
                  && not (valid_index a (start - matched))
                then matched - 1
                else matched
              in
              (before, after)
          in
          iter_matches a start seed_length b (start_in_b start) to_b
            (fun found ->
              let after_seed = found + seed_length in
              let upper =
                seed_length
                + min prefix_len (to_b - after_seed)
                + min suffix_len (found - from_b)
              in
              (match !best with
              | Some (_, _, previous) when previous >= upper -> ()
              | previous -> (
                  let before, after = extend found after_seed in
                  let matched = seed_length + after + before in
                  match previous with
                  | Some (_, _, size) when size >= matched -> ()
                  | _ -> best := Some (start - before, found - before, matched)));
              true);
          search stop)
      in
      search (from_a + size);
      match !best with
      | None when min_size >= 0 -> seeds (size / 2)
      | result -> result
  in
  seeds size

let reverse_match = Option.map (fun (a, b, size) -> (b, a, size))

let half_match a from_a to_a b from_b to_b =
  let try_seeds a from_a to_a b from_b to_b =
    let len_a = to_a - from_a and len_b = to_b - from_b in
    if len_a < 4 || len_b * 2 < len_a then None
    else find_match a from_a to_a b from_b to_b ~size:(len_a / 4) ~min_size:(-1)
  in
  if to_a - from_a < to_b - from_b then
    reverse_match (try_seeds b from_b to_b a from_a to_a)
  else try_seeds a from_a to_a b from_b to_b

module Frontier = struct
  type t = {
    mutable diagonals : int array;
    mutable used : int;
    mutable start : int;
    mutable stop : int;
  }

  let create () =
    { diagonals = [| -1; -1; -1 |]; used = 0; start = 0; stop = 0 }

  let center t = Array.length t.diagonals / 2

  let reset t =
    let mid = center t in
    Array.fill t.diagonals (mid - t.used - 1) ((2 * t.used) + 3) (-1);
    t.diagonals.(mid + 1) <- 0;
    t.used <- 0;
    t.start <- 0;
    t.stop <- 0

  (* Scan limits and timeouts often stop far short of a full-width frontier. *)
  let reserve t depth =
    let mid = center t in
    if depth >= mid then (
      let larger_mid = mid * 2 in
      let grown = Array.make ((2 * larger_mid) + 1) (-1) in
      Array.blit t.diagonals 0 grown (larger_mid - mid)
        (Array.length t.diagonals);
      t.diagonals <- grown);
    t.used <- depth

  let get t k =
    let mid = center t in
    if k < -mid || k > mid then -1 else t.diagonals.(mid + k)

  let advance t ~depth ~len_x ~len_y ~bound ~other ~from_back ~matches =
    reserve t depth;
    let mid = center t in
    let rec snake k x =
      let y = x - k in
      if x < len_x && y < len_y && matches x y then snake k (x + 1) else x
    in
    let rec diagonal k =
      if k > depth - t.stop then None
      else
        let index = mid + k in
        let start_x =
          if
            k = -depth
            || (k <> depth && t.diagonals.(index - 1) < t.diagonals.(index + 1))
          then t.diagonals.(index + 1)
          else t.diagonals.(index - 1) + 1
        in
        let x = snake k start_x in
        let y = x - k in
        t.diagonals.(index) <- x;
        if x > len_x then (
          t.stop <- t.stop + 2;
          diagonal (k + 2))
        else if y > len_y then (
          t.start <- t.start + 2;
          diagonal (k + 2))
        else
          match other with
          | None -> diagonal (k + 2)
          | Some other ->
              let opposite = len_x - len_y - k in
              if opposite < -bound || opposite >= bound then diagonal (k + 2)
              else
                let x_other = get other opposite in
                if x_other < 0 || x < len_x - x_other then diagonal (k + 2)
                else if from_back then Some (x_other, x_other - opposite)
                else Some (x, y)
    in
    diagonal (-depth + t.start)
end

type work = {
  scan_limit : int;
  expired : unit -> bool;
  mutable precise : bool;
  front : Frontier.t;
  back : Frontier.t;
}

type step =
  | Single of change
  | Pair of change * change
  | Split of change * change

let find_diff work a b =
  let rec solve range =
    let { from_a; to_a; from_b; to_b } = range in
    let prefix = common_prefix a from_a to_a b from_b to_b in
    let from_a = from_a + prefix and from_b = from_b + prefix in
    let suffix = common_suffix a from_a to_a b from_b to_b in
    let to_a = to_a - suffix and to_b = to_b - suffix in
    let len_a = to_a - from_a and len_b = to_b - from_b in
    if len_a = 0 || len_b = 0 then Single (change from_a to_a from_b to_b)
    else
      let contained =
        if len_a > len_b then
          Option.map
            (fun found ->
              ( change from_a found from_b from_b,
                change (found + len_b) to_a to_b to_b ))
            (first_match b from_b len_b a from_a to_a)
        else if len_b > len_a then
          Option.map
            (fun found ->
              ( change from_a from_a from_b found,
                change to_a to_a (found + len_a) to_b ))
            (first_match a from_a len_a b from_b to_b)
        else None
      in
      match contained with
      | Some (first, second) -> Pair (first, second)
      | None when len_a = 1 || len_b = 1 ->
          Single (change from_a to_a from_b to_b)
      | None -> (
          match half_match a from_a to_a b from_b to_b with
          | Some (shared_a, shared_b, size) ->
              Split
                ( change from_a shared_a from_b shared_b,
                  change (shared_a + size) to_a (shared_b + size) to_b )
          | None -> find_snake from_a to_a from_b to_b)
  and crude_match from_a to_a from_b to_b =
    work.precise <- false;
    let len_a = to_a - from_a and len_b = to_b - from_b in
    let shared =
      if len_a < len_b then
        reverse_match
          (find_match b from_b to_b a from_a to_a ~size:(len_a / 6) ~min_size:50)
      else find_match a from_a to_a b from_b to_b ~size:(len_b / 6) ~min_size:50
    in
    match shared with
    | None -> Single (change from_a to_a from_b to_b)
    | Some (shared_a, shared_b, size) ->
        Split
          ( change from_a shared_a from_b shared_b,
            change (shared_a + size) to_a (shared_b + size) to_b )
  and find_snake from_a to_a from_b to_b =
    let len_a = to_a - from_a and len_b = to_b - from_b in
    let short = min len_a len_b in
    let exceeds factor =
      Int64.of_int short > Int64.mul (Int64.of_int work.scan_limit) factor
    in
    if (work.scan_limit < 1_000_000_000 && exceeds 16L) || work.expired () then
      if exceeds 64L then Single (change from_a to_a from_b to_b)
      else crude_match from_a to_a from_b to_b
    else
      let bound = (len_a + len_b + 1) / 2 in
      Frontier.reset work.front;
      Frontier.reset work.back;
      let same_unit_at x y =
        x >= 0 && y >= 0 && x < length a && y < length b && code a x = code b y
      in
      let forward_matches x y = same_unit_at (from_a + x) (from_b + y) in
      let reverse_matches x y = same_unit_at (to_a - x - 1) (to_b - y - 1) in
      let odd = (len_a - len_b) mod 2 <> 0 in
      let other_front = if odd then Some work.back else None in
      let other_back = if odd then None else Some work.front in
      let rec scan depth =
        if depth = bound then Single (change from_a to_a from_b to_b)
        else if depth > work.scan_limit || (depth land 63 = 0 && work.expired ())
        then crude_match from_a to_a from_b to_b
        else
          let overlap =
            match
              Frontier.advance work.front ~depth ~len_x:len_a ~len_y:len_b
                ~bound ~other:other_front ~from_back:false
                ~matches:forward_matches
            with
            | Some _ as found -> found
            | None ->
                Frontier.advance work.back ~depth ~len_x:len_a ~len_y:len_b
                  ~bound ~other:other_back ~from_back:true
                  ~matches:reverse_matches
          in
          match overlap with
          | None -> scan (depth + 1)
          | Some (x, y) ->
              let split_a = from_a + x and split_b = from_b + y in
              let valid_a = valid_index a split_a
              and valid_b = valid_index b split_b in
              let split_a = if valid_a then split_a else split_a + 1 in
              let split_b = if valid_b then split_b else split_b + 1 in
              if
                ((not valid_a) && split_a = to_a)
                || ((not valid_b) && split_b = to_b)
              then Single (change from_a to_a from_b to_b)
              else if
                split_a < from_a || split_a > to_a || split_b < from_b
                || split_b > to_b
                || (split_a = from_a && split_b = from_b)
                || (split_a = to_a && split_b = to_b)
              then (
                (* An unchanged bisection can occur around surrogate boundaries. *)
                work.precise <- false;
                Single (change from_a to_a from_b to_b))
              else
                Split
                  ( change from_a split_a from_b split_b,
                    change split_a to_a split_b to_b )
      in
      scan 0
  in
  (* Visit the left subproblem first, collecting changes in one pass. The
     explicit stack also bounds the host call stack under Melange. *)
  let rec walk pending changes =
    match pending with
    | [] -> List.rev changes
    | next :: rest -> (
        match solve next with
        | Single range -> walk rest (range :: changes)
        | Pair (first, second) -> walk rest (second :: first :: changes)
        | Split (left, right) -> walk (left :: right :: rest) changes)
  in
  walk [ change 0 (length a) 0 (length b) ] []

let merge_adjacent min_gap changes =
  let rec loop acc = function
    | [] -> List.rev acc
    | next :: rest -> (
        match acc with
        | prev :: earlier
          when prev.to_a > next.from_a - min_gap
               && prev.to_b > next.from_b - min_gap ->
            loop
              (change prev.from_a next.to_a prev.from_b next.to_b :: earlier)
              rest
        | _ -> loop (next :: acc) rest)
  in
  loop [] changes

let trim a b range =
  let prefix =
    common_prefix a range.from_a range.to_a b range.from_b range.to_b
  in
  let from_a = range.from_a + prefix and from_b = range.from_b + prefix in
  let suffix = common_suffix a from_a range.to_a b from_b range.to_b in
  change from_a (range.to_a - suffix) from_b (range.to_b - suffix)

let normalize a b changes =
  let rec pass changes =
    let rec process moved acc = function
      | [] -> if moved then pass (List.rev acc) else List.rev acc
      | current :: rest ->
          let range = trim a b current in
          let len_a = range.to_a - range.from_a
          and len_b = range.to_b - range.from_b in
          let prev_end = match acc with [] -> 0 | prev :: _ -> prev.to_a in
          let next_start =
            match rest with [] -> length a | next :: _ -> next.from_a
          in
          let before = range.from_a - prev_end
          and after = next_start - range.to_a in
          let shift =
            if (len_a > 0 && len_b > 0) || before = 0 || after = 0 then 0
            else
              let text, start, stop =
                if len_a > 0 then (a, range.from_a, range.to_a)
                else (b, range.from_b, range.to_b)
              in
              let size = stop - start in
              if
                before <= size
                && equal_ranges a prev_end text (stop - before) before
              then -before
              else if
                after <= size && equal_ranges a range.to_a text start after
              then after
              else 0
          in
          process (moved || shift <> 0) (offset range shift :: acc) rest
    in
    process false [] (merge_adjacent 1 changes)
  in
  pass changes

let ascii_word unit =
  (unit > 48 && unit < 58)
  || (unit > 64 && unit < 91)
  || (unit > 96 && unit < 123)

let supplementary high low = 0x10000 + ((high - 0xd800) lsl 10) + low - 0xdc00

let word_width scalar width =
  if Merge_word_char.is_word_char scalar then width else 0

let word_char_before text pos =
  if pos <= 0 then 0
  else
    let prev = code text (pos - 1) in
    if prev < 192 then if ascii_word prev then 1 else 0
    else if
      low_surrogate prev && pos >= 2 && high_surrogate (code text (pos - 2))
    then word_width (supplementary (code text (pos - 2)) prev) 2
    else if low_surrogate prev && pos >= 2 then
      (* RegExp.test sees both unpaired units in the upstream two-unit slice. *)
      word_width (code text (pos - 2)) 2
    else word_width prev 1

let word_char_after text pos =
  if pos >= length text then 0
  else
    let next = code text pos in
    if next < 192 then if ascii_word next then 1 else 0
    else if high_surrogate next && pos + 1 < length text then
      let following = code text (pos + 1) in
      if low_surrogate following then
        word_width (supplementary next following) 2
      else word_width following 2
    else word_width next 1

let word_boundary_before text pos max_scan =
  let rec loop cur step =
    if step = 8 then pos
    else
      let width = word_char_before text cur in
      if width = 0 || cur - width < pos - max_scan then cur
      else loop (cur - width) (step + 1)
  in
  if pos = 0 || word_char_after text pos = 0 then pos else loop pos 0

let word_boundary_after text pos max_scan =
  let rec loop cur step =
    if step = 8 then pos
    else
      let width = word_char_after text cur in
      if width = 0 || cur + width > pos + max_scan then cur
      else loop (cur + width) (step + 1)
  in
  if pos = length text || word_char_before text pos = 0 then pos else loop pos 0

let align_line text start stop max_before max_after =
  let rec first_lf pos =
    if pos >= stop then None
    else if code text pos = 10 then Some pos
    else first_lf (pos + 1)
  in
  let rec last_lf pos =
    if code text (pos - 1) = 10 then pos else last_lf (pos - 1)
  in
  match first_lf start with
  | None -> 0
  | Some first ->
      let after = first - start in
      if after <= max_after && equal_ranges text start text stop after then
        after
      else
        let last = last_lf stop in
        let before = stop - last in
        if
          before <= max_before
          && equal_ranges text (start - before) text last before
        then -before
        else 0

let adjust a b range prev_end next_start =
  let len_a = range.to_a - range.from_a and len_b = range.to_b - range.from_b in
  if (len_a = 0 || len_b = 0) && len_a <= 3 && len_b <= 3 then range
  else
    let max_before = range.from_a - prev_end
    and max_after = next_start - range.to_a in
    let left = word_boundary_before a range.from_a max_before in
    let right = word_boundary_after a range.to_a max_after in
    let before = range.from_a - left and after = right - range.to_a in
    let range, before, after =
      if (len_a > 0 && len_b > 0) || before = 0 || after = 0 then
        (range, before, after)
      else
        let text, start, stop =
          if len_a > 0 then (a, range.from_a, range.to_a)
          else (b, range.from_b, range.to_b)
        in
        let size = max len_a len_b in
        if size > before && equal_ranges a left text (stop - before) before then
          let moved = offset range (-before) in
          let right =
            word_boundary_after a moved.to_a (next_start - moved.to_a)
          in
          (moved, 0, right - moved.to_a)
        else if size > after && equal_ranges a range.to_a text start after then
          let moved = offset range after in
          let left =
            word_boundary_before a moved.from_a (moved.from_a - prev_end)
          in
          (moved, moved.from_a - left, 0)
        else (range, before, after)
    in
    if before > 0 || after > 0 then
      change (range.from_a - before) (range.to_a + after)
        (range.from_b - before) (range.to_b + after)
    else if len_a = 0 then
      offset range (align_line b range.from_b range.to_b max_before max_after)
    else if len_b = 0 then
      offset range (align_line a range.from_a range.to_a max_before max_after)
    else range

let default_config = config ()

let diff ?(config = default_config) a b =
  match config.override with
  | Some raw -> { changes = raw a b; precise = true }
  | None ->
      let expired =
        match config.timeout with
        | None -> fun () -> false
        | Some (timeout_ms, now_ms) ->
            let deadline = now_ms () +. float_of_int timeout_ms in
            fun () -> deadline > 0. && now_ms () > deadline
      in
      let changes, precise =
        if length a = length b && equal_ranges a 0 b 0 (length a) then ([], true)
        else
          let work =
            {
              scan_limit = config.scan_limit;
              expired;
              precise = true;
              front = Frontier.create ();
              back = Frontier.create ();
            }
          in
          let raw = find_diff work a b in
          (normalize a b raw, work.precise)
      in
      { changes; precise }

let presentable_diff ?config a b =
  let raw = diff ?config a b in
  let rec process prev_end acc = function
    | [] -> List.rev acc
    | range :: rest ->
        let next_start =
          match rest with [] -> length a | next :: _ -> next.from_a
        in
        let adjusted = adjust a b range prev_end next_start in
        process adjusted.to_a (adjusted :: acc) rest
  in
  { raw with changes = merge_adjacent 3 (process 0 [] raw.changes) }
