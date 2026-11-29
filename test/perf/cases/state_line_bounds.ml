open Codemirror_ml_state
open Codemirror_perf

type state = {
  doc : Text.t;
  number : int;
  from : int;
  mutable checksum : int;
}

let workload name query size =
  let prepare ~iterations:_ =
    let short_line = Utf16.of_utf8 "abcdefgh" in
    let long_line = Utf16.of_utf8 (String.make size 'a') in
    let line_count = size / 32 in
    let number = (line_count / 2) + 1 in
    let doc =
      Text.of_lines
        (List.init line_count (fun index ->
             if index + 1 = number then long_line else short_line))
    in
    let from = (number - 1) * (Utf16.length short_line + 1) in
    { doc; number; from; checksum = 0 }
  in
  let run state ~iterations =
    for index = 0 to iterations - 1 do
      let bounds : Text.line_bounds = query state index in
      state.checksum <-
        ((state.checksum * 31) + bounds.from + bounds.to_ + bounds.number)
        land 0xffffff
    done
  in
  let observe state : Bench.observation =
    {
      checksum = state.checksum;
      counters =
        [ ("document_utf16_units", Text.length state.doc);
          ("document_lines", Text.lines state.doc) ];
      sharing = None;
    }
  in
  Bench.Case
    { name; size; size_unit = "queried_line_utf16_units"; prepare; run; observe }

let cases =
  List.concat_map
    (fun size ->
      [ workload "state/line-bounds-by-number"
          (fun state _ -> Text.line_bounds state.doc state.number)
          size;
        workload "state/line-bounds-at"
          (fun state index -> Text.line_bounds_at state.doc
              (state.from + (size / 2) + (index land 15)))
          size ])
    [ 32_768; 262_144; 2_097_152 ]
