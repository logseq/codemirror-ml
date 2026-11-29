open Codemirror_ml_state
module Input = Lezer_common.Input
module Doc_input = Codemirror_ml_language.Doc_input

let check_document label lines =
  let doc = Text.of_lines (List.map Utf16.of_code_units lines) in
  let expected =
    let rec separate = function
      | ([] | [ _ ]) as last -> last
      | line :: rest -> line :: [| 0x0a |] :: separate rest
    in
    separate lines
  in
  let flat = Array.concat expected in
  let length = Array.length flat in
  let chunk_ends = Array.make (length + 1) length in
  let offset = ref 0 in
  List.iter
    (fun segment ->
      let count = Array.length segment in
      Array.fill chunk_ends !offset count (!offset + count);
      offset := !offset + count)
    expected;
  let input = Doc_input.create doc in
  if Input.length input <> length || not (Input.line_chunks input) then
    failwith (label ^ ": wrong input metadata");
  let clip pos = max 0 (min pos length) in
  let check_slice start stop actual request =
    let expected = Array.sub flat start (stop - start) in
    if Input.Text.to_code_units actual <> expected then
      failwith (Printf.sprintf "%s: %s" label request)
  in
  let chunk from =
    let actual = Input.chunk input ~from in
    let start = clip from in
    check_slice start chunk_ends.(start) actual
      (Printf.sprintf "wrong chunk at %d" from)
  in
  let read from to_ =
    let actual = Input.read input ~from ~to_ in
    let start = clip from in
    check_slice start
      (max start (clip to_))
      actual
      (Printf.sprintf "wrong read from %d to %d" from to_)
  in
  read 0 length;
  chunk length;
  for from = 0 to length do
    chunk from;
    chunk from;
    read from (from + 1);
    read from chunk_ends.(from);
    read (from - 2) (from + 2);
    read (from + 2) from
  done;
  for from = length downto 0 do
    chunk from;
    read from (from + 3)
  done;
  chunk (length + 9);
  chunk (-3);
  chunk length;
  chunk 0;
  read (-3) (length + 9);
  read (length + 3) (length + 9)

let check_shared_chunk () =
  let doc = Text.of_lines [ Utf16.of_utf8 "let x = 42" ] in
  let stored_line = (Text.line_at doc 0).text in
  if Input.chunk (Doc_input.create doc) ~from:0 != stored_line then
    failwith "contiguous DocInput chunk should share editor line storage"

let () =
  check_shared_chunk ();
  check_document "empty" [ [||] ];
  check_document "UTF-16 and structural breaks"
    [
      [||];
      [| 0x61; 0xd83d; 0xde00; 0xd800; 0x0a; 0x62 |];
      [||];
      [| 0xdc00 |];
      [||];
    ];
  check_document "branched document"
    (List.init 1100 (fun i ->
         if i mod 11 = 0 then [||] else [| 0x61; i; 0x62 |]));
  check_document "internally segmented long line"
    [ Array.init 1030 (fun i -> 0xd7ff + (i mod 4)); [||] ]
