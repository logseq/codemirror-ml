(* Based on CodeMirror regexp.ts at d1153bef3f36e9576108f928f0bc3251ff7ba4c9.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license. *)

open Search_text

type exec_match = {
  groups : span option array;
  named_groups : (t * span option) list;
}

module type Engine = sig
  type compiled
  type subject
  type error

  val compile : pattern:t -> ignore_case:bool -> (compiled, error) result
  val prepare : t -> subject
  val exec : compiled -> subject -> from:int -> exec_match option
end

let multiline pattern =
  let rec scan pos =
    if pos = length pattern then false
    else
      match get pattern pos with
      | 10 | 13 -> true
      | 91 when pos + 1 < length pattern && get pattern (pos + 1) = 94 -> true
      | 92 when pos + 1 < length pattern ->
        (match get pattern (pos + 1) with
         | 115 | 87 | 68 | 110 | 114 -> true
         | _ -> scan (pos + 1))
      | _ -> scan (pos + 1)
  in
  scan 0

let line_at_lf document pos =
  let rec start pos =
    if pos = 0 || get document (pos - 1) = 10 then pos else start (pos - 1)
  in
  let rec finish pos =
    if pos = length document || get document pos = 10 then pos else finish (pos + 1)
  in
  { from = start pos; to_ = finish pos }

let rec to_char_end document pos =
  if pos >= length document then pos
  else
    let unit = get document pos in
    if 0xDC00 <= unit && unit <= 0xDFFF then to_char_end document (pos + 1)
    else pos

let whole_range result =
  match Array.get result.groups 0 with
  | Some full_match -> full_match
  | None -> invalid_arg "Regexp_cursor: missing whole-match range"

let result_for input input_offset result full_range =
  let absolute { from; to_ } = { from = from + input_offset; to_ = to_ + input_offset } in
  let matched = slice input ~from:full_range.from ~to_:full_range.to_ in
  let capture range =
    Option.map
      (fun { from; to_ } ->
        { Search_regexp.text = slice input ~from ~to_;
          span = Some (absolute { from; to_ }) })
      range
  in
  let captures = Array.init (Array.length result.groups - 1) (fun i -> capture result.groups.(i + 1)) in
  let named_captures = List.map (fun (key, range) -> key, capture range) result.named_groups in
  { Search_regexp.span = absolute full_range; matched; captures; named_captures; input; input_offset }

module Make (Engine : Engine) = struct
  type chunk = { range : span; text : t; subject : Engine.subject }

  let chunk source range =
    let text = slice source ~from:range.from ~to_:range.to_ in
    { range; text; subject = Engine.prepare text }

  let by_line ~line_at ~compiled ~test ~from ~to_ document =
    let load pos =
      let line = line_at document pos in
      chunk document { line with to_ = min line.to_ to_ }
    in
    let current = ref (Some (load from)) in
    let match_pos = ref (to_char_end document from) in
    let previous_to = ref (-1) in
    let advance line =
      current := if line.range.to_ < to_ then Some (load (line.range.to_ + 1)) else None
    in
    let rec next () =
      match !current with
      | None -> None
      | Some line ->
        let exec =
          if !match_pos > to_ then None
          else Engine.exec compiled line.subject ~from:(max 0 (!match_pos - line.range.from))
        in
        match exec with
        | None ->
          advance line;
          next ()
        | Some raw ->
          let range = whole_range raw in
          let start = line.range.from + range.from and stop = line.range.from + range.to_ in
          match_pos := to_char_end document (if start = stop then stop + 1 else stop);
          if start = line.range.to_ then advance line;
          if start < stop || start > !previous_to then
            let found = result_for line.text line.range.from raw range in
            if test found then (
              previous_to := stop;
              Some found)
            else next ()
          else next ()
    in
    next

  let across_lines ~line_at ~compiled ~test ~from ~to_ document =
    let load length =
      let to_ = if length >= to_ - from then to_ else (line_at document (from + length)).to_ in
      chunk document { from; to_ }
    in
    let current = ref (load 5000) in
    let match_pos = ref (to_char_end document from) in
    let finished = ref false in
    let rec next () =
      if !finished then None
      else
        let flat = !current in
        let offset = !match_pos - flat.range.from in
        let exec =
          match Engine.exec compiled flat.subject ~from:offset with
          | Some raw ->
            let range = whole_range raw in
            if range.from = offset && range.to_ = offset then
              Engine.exec compiled flat.subject ~from:(offset + 1)
            else Some raw
          | None -> None
        in
        match exec with
        | Some raw ->
          let range = whole_range raw in
          if flat.range.to_ >= to_ || range.to_ <= length flat.text - 10 then (
            let stop = flat.range.from + range.to_ in
            match_pos := to_char_end document (if range.from = range.to_ then stop + 1 else stop);
            let found = result_for flat.text flat.range.from raw range in
            if test found then Some found else next ())
          else grow flat
        | None -> grow flat
    and grow flat =
      if flat.range.to_ = to_ then (
        finished := true;
        None)
      else (
        let size = length flat.text in
        current := load (if size >= (to_ - from) - size then to_ - from else size * 2);
        next ())
    in
    next

  let backend ?(line_at = line_at_lf) () =
    let valid_pattern pattern = Result.is_ok (Engine.compile ~pattern ~ignore_case:false) in
    let open_cursor ~pattern ~ignore_case ~test ~from ~to_ document =
      if from < 0 || from > to_ || to_ > length document then invalid_arg "Regexp_cursor: invalid range";
      Result.map
        (fun compiled ->
          let strategy = if multiline pattern then across_lines else by_line in
          strategy ~line_at ~compiled ~test ~from ~to_ document)
        (Engine.compile ~pattern ~ignore_case)
    in
    { Search_regexp.valid_pattern; open_cursor }
end
