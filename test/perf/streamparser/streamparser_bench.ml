module Stream = Codemirror_ml_streamparser.String_stream
module Text = Stream.Text

let small = 8192
let large = 32768
let repeats = 12
let samples = 5
let max_time_ratio = 12.

let text length unit_at = Result.get_ok (Text.init length unit_at)
let stream = Stream.create ~tab_size:4 ~indent_unit:2

let workloads length =
  let search = stream (text length (fun _ -> 97)) in
  let needle_length = length / 2 in
  let needle =
    text needle_length (fun index -> if index = needle_length - 1 then 98 else 97)
  in
  let miss_long_overlap () =
    Stream.set_pos search 0;
    if Stream.skip_to search needle then failwith "overlap needle matched"
  in
  let indentation = text length (fun _ -> 0x20) in
  let repeat_indentation () =
    let s = stream indentation in
    for _ = 1 to length do
      if Stream.indentation s <> length then failwith "wrong indentation"
    done
  in
  let line = text length (fun _ -> 97) in
  let token_views_and_columns () =
    let s = stream line in
    for i = 0 to (length / 8) - 1 do
      let from = i * 8 in
      Stream.set_start s from;
      Stream.set_pos s (from + 8);
      if Stream.column s <> from || Text.length (Stream.current s) <> 8 then
        failwith "wrong token slice or column"
    done
  in
  [
    ("overlapping substring miss", miss_long_overlap);
    ("repeat cached indentation", repeat_indentation);
    ("token views and columns", token_views_and_columns);
  ]

let run workload =
  for _ = 1 to repeats do
    workload ()
  done
