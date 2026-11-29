(* Based on CodeMirror search's cursor.ts at d1153bef.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others. MIT licensed. *)

module Text = Search_text

type string_match = { span : Text.span; precise : bool }
type ascii_normalization = Identity | Lowercase

type t = {
  doc : Text.t;
  limit : int;
  query : int array;
  prefix : int array;
  normalize : Text.t -> Text.t;
  normalize_ascii : ascii_normalization option;
  test : string_match -> bool;
  offsets : int array;
  precision : bool array;
  mutable position : int;
  mutable write : int;
  mutable matched : int;
}

(* The prefix table retains the same overlapping candidates as the upstream
   cursor's list of partial matches without visiting each candidate per unit. *)
let rec advance (query : int array) prefix matched unit =
  if query.(matched) = unit then matched + 1
  else if matched = 0 then 0
  else advance query prefix prefix.(matched - 1) unit

let prefix_table query =
  let prefix = Array.make (Array.length query) 0 in
  for index = 1 to Array.length query - 1 do
    prefix.(index) <- advance query prefix prefix.(index - 1) query.(index)
  done;
  prefix

let create ~nfkd ?(normalize = Fun.id) ?normalize_ascii
    ?(test = fun _ -> true) ?(from = 0) ?to_
    ~query doc =
  let length = Text.length doc in
  let limit = Option.value to_ ~default:length in
  if from < 0 || limit < from || limit > length then
    invalid_arg "Search_cursor.create";
  let normalize text = normalize (nfkd text) in
  let query = Text.to_code_units (normalize query) in
  let size = Array.length query in
  {
    doc;
    limit;
    query;
    prefix = prefix_table query;
    normalize;
    normalize_ascii;
    test;
    offsets = Array.make size 0;
    precision = Array.make size false;
    position = from;
    write = 0;
    matched = 0;
  }

let code_point_end cursor start first =
  let next = start + 1 in
  if first >= 0xD800 && first <= 0xDBFF && next < cursor.limit then
    let second = Text.get cursor.doc next in
    if second >= 0xDC00 && second <= 0xDFFF then next + 1 else next
  else next

let push cursor ~unit ~offset ~precise ~end_ ~end_precise =
  let size = Array.length cursor.query in
  cursor.offsets.(cursor.write) <- offset;
  cursor.precision.(cursor.write) <- precise;
  cursor.write <- (if cursor.write + 1 = size then 0 else cursor.write + 1);
  let matched = advance cursor.query cursor.prefix cursor.matched unit in
  if matched < size then (
    cursor.matched <- matched;
    None)
  else (
    cursor.matched <- cursor.prefix.(size - 1);
    let from = cursor.offsets.(cursor.write) in
    let candidate =
      {
        span = Text.{ from; to_ = end_ };
        precise = cursor.precision.(cursor.write) && end_precise;
      }
    in
    if cursor.test candidate then Some candidate else None)

let rec scan_normalized cursor original normalized end_ index offset precise =
  let length = Text.length normalized in
  if index = length then None
  else
    let unit = Text.get normalized index in
    let end_precise = index = length - 1 in
    match push cursor ~unit ~offset ~precise ~end_ ~end_precise with
    | Some _ as found -> found
    | None ->
        let same =
          precise
          && index < Text.length original
          && Text.get original index = unit
        in
        let offset = if same then offset + 1 else offset in
        scan_normalized cursor original normalized end_ (index + 1) offset same

let rec scan cursor =
  if cursor.position = cursor.limit then None
  else
    let start = cursor.position in
    let first = Text.get cursor.doc start in
    let end_ = code_point_end cursor start first in
    cursor.position <- end_;
    let found =
      match cursor.normalize_ascii with
      | Some normalization when first < 0x80 ->
          let unit =
            if normalization = Lowercase && 0x41 <= first && first <= 0x5a
            then first + 0x20 else first
          in
          if cursor.matched = 0 && unit <> cursor.query.(0) then None
          else push cursor ~unit ~offset:start ~precise:true ~end_ ~end_precise:true
      | _ ->
          let original = Text.slice cursor.doc ~from:start ~to_:end_ in
          let normalized = cursor.normalize original in
          scan_normalized cursor original normalized end_ 0 start true
    in
    match found with
    | Some _ as found -> found
    | None -> scan cursor

let next_overlapping cursor =
  if Array.length cursor.query = 0 then None else scan cursor

let next cursor =
  cursor.matched <- 0;
  next_overlapping cursor
