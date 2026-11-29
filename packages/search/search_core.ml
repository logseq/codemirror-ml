(* Based on CodeMirror search's search.ts at d1153bef.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others. MIT licensed. *)

module Text = Search_text

type span = Text.span = { from : int; to_ : int }
type string_match = Search_cursor.string_match = { span : span; precise : bool }
type string_cursor = Search_cursor.t

let string_cursor = Search_cursor.create
let next = Search_cursor.next
let next_overlapping = Search_cursor.next_overlapping

type capture = Search_regexp.capture = { text : Text.t; span : span option }

type regexp_match = Search_regexp.t = {
  span : span;
  matched : Text.t;
  captures : capture option array;
  named_captures : (Text.t * capture option) list;
  input : Text.t;
  input_offset : int;
}

type direction = Forward | Backward

type unicode = {
  nfkd : Text.t -> Text.t;
  lowercase : Text.t -> Text.t;
  cluster_break : Text.t -> int -> direction -> int;
}

type 'context environment = {
  doc : Text.t;
  context : 'context;
  unicode : unicode;
  is_word : Text.t -> bool;
}

type 'context query = {
  search : Text.t;
  replace : Text.t;
  case_sensitive : bool;
  literal : bool;
  regexp : bool;
  whole_word : bool;
  unquoted : Text.t;
  test : (Text.t -> 'context -> span -> bool) option;
}

let unquote ~literal text =
  if literal then text
  else
    let length = Text.length text in
    let decoded = Array.make length 0 in
    let rec decode read write =
      if read = length then
        if write = length then text
        else Text.of_code_units (Array.sub decoded 0 write)
      else
        let unit = Text.get text read in
        let escape =
          if unit <> 0x5C || read + 1 = length then None
          else
            match Text.get text (read + 1) with
            | 0x6E -> Some 0x0A
            | 0x72 -> Some 0x0D
            | 0x74 -> Some 0x09
            | 0x5C -> Some 0x5C
            | _ -> None
        in
        match escape with
        | Some escaped ->
            decoded.(write) <- escaped;
            decode (read + 2) (write + 1)
        | None ->
            decoded.(write) <- unit;
            decode (read + 1) (write + 1)
    in
    decode 0 0

let query ?(replace = Text.empty) ?(case_sensitive = false) ?(literal = false)
    ?(regexp = false) ?(whole_word = false) ?test search =
  {
    search;
    replace;
    case_sensitive;
    literal;
    regexp;
    whole_word;
    unquoted = unquote ~literal search;
    test;
  }

let valid ~valid_regexp spec =
  Text.length spec.search > 0 && ((not spec.regexp) || valid_regexp spec.search)

let equal a b =
  Text.equal a.search b.search
  && Text.equal a.replace b.replace
  && a.case_sensitive = b.case_sensitive
  && a.regexp = b.regexp
  && a.whole_word = b.whole_word
  &&
  match (a.test, b.test) with
  | None, None -> true
  | Some a, Some b -> a == b
  | _ -> false

let validate_range operation doc { from; to_ } =
  if from < 0 || to_ < from || to_ > Text.length doc then invalid_arg operation

let whole_word env input from to_ =
  let cluster position direction =
    let edge = env.unicode.cluster_break input position direction in
    match direction with
    | Backward -> Text.slice input ~from:edge ~to_:position
    | Forward -> Text.slice input ~from:position ~to_:edge
  in
  let word position direction = env.is_word (cluster position direction) in
  ((not (word from Backward)) || not (word from Forward))
  && ((not (word to_ Forward)) || not (word to_ Backward))

let string_word_test env ~from ~to_ =
  let doc = env.doc in
  let doc_length = Text.length doc in
  let is_line_break index = Text.get doc index = 0x0A in
  let rec find_start index =
    if index = from || is_line_break (index - 1) then index
    else find_start (index - 1)
  in
  let rec find_end index =
    if index = to_ || is_line_break index then index else find_end (index + 1)
  in
  (* Text.iterRange emits bounded line segments and separate line breaks.
     Cache the segment containing the last match's ending code unit. *)
  let buffer_from = ref 0 in
  let buffer_to = ref 0 in
  fun ({ from = start; to_ = end_ } : span) ->
    let last = end_ - 1 in
    if last < !buffer_from || last >= !buffer_to then
      if is_line_break last then (
        buffer_from := last;
        buffer_to := end_)
      else (
        buffer_from := find_start last;
        buffer_to := find_end end_);
    let left, right =
      if !buffer_from >= start || !buffer_to <= end_ then
        (max 0 (start - 2), end_ + min 2 (doc_length - end_))
      else (!buffer_from, !buffer_to)
    in
    let buffer = Text.slice doc ~from:left ~to_:right in
    whole_word env buffer (start - left) (end_ - left)

let search_bounds from to_ doc =
  { from; to_ = Option.value to_ ~default:(Text.length doc) }

let string_query_cursor ?(from = 0) ?to_ env spec =
  if spec.regexp then invalid_arg "Search_core.string_query_cursor";
  let { to_; _ } = search_bounds from to_ env.doc in
  let accepts_word =
    if spec.whole_word then string_word_test env ~from ~to_ else fun _ -> true
  in
  let test { Search_cursor.span = { from; to_ } as span; _ } =
    accepts_word span
    &&
    match spec.test with
    | None -> true
    | Some test -> test (Text.slice env.doc ~from ~to_) env.context span
  in
  let normalize =
    if spec.case_sensitive then Fun.id else env.unicode.lowercase
  in
  string_cursor ~nfkd:env.unicode.nfkd ~normalize ~test ~from ~to_
    ~query:spec.unquoted env.doc

let regexp_query_cursor (backend : _ Search_regexp.backend) ?(from = 0) ?to_ env
    spec =
  if not spec.regexp then invalid_arg "Search_core.regexp_query_cursor";
  let range = search_bounds from to_ env.doc in
  validate_range "Search_core.regexp_query_cursor" env.doc range;
  let test ({ span; matched; input; input_offset; _ } : regexp_match) =
    ((not spec.whole_word)
    || Text.length matched = 0
    || whole_word env input (span.from - input_offset) (span.to_ - input_offset)
    )
    &&
    match spec.test with
    | None -> true
    | Some test -> test matched env.context span
  in
  backend.Search_regexp.open_cursor ~pattern:spec.search
    ~ignore_case:(not spec.case_sensitive) ~test ~from:range.from ~to_:range.to_
    env.doc

let find_string env spec ~direction ~selection =
  validate_range "Search_core.find_string" env.doc selection;
  let length = Text.length env.doc in
  let query_length = Text.length spec.unquoted in
  let first from to_ =
    next_overlapping (string_query_cursor ~from ~to_ env spec)
  in
  let rec last from to_ =
    let chunk_size = 10_000 in
    let start = max from (max from (to_ - chunk_size) - query_length) in
    let cursor = string_query_cursor ~from:start ~to_ env spec in
    let rec scan found =
      match next_overlapping cursor with
      | Some _ as candidate -> scan candidate
      | None -> found
    in
    match scan None with
    | None when start > from -> last from (to_ - chunk_size)
    | result -> result
  in
  let found =
    match direction with
    | Forward -> (
        match first selection.to_ length with
        | Some _ as found -> found
        | None ->
            first 0 (selection.from + min query_length (length - selection.from))
        )
    | Backward -> (
        match last 0 selection.from with
        | Some _ as found -> found
        | None -> last (max 0 (selection.to_ - query_length)) length)
  in
  match found with
  | Some { Search_cursor.span; _ } when span = selection -> None
  | _ -> found

let find_regexp backend env spec ~direction ~selection =
  validate_range "Search_core.find_regexp" env.doc selection;
  let length = Text.length env.doc and chunk_size = 10_000 in
  let first from to_ =
    Result.map (fun next -> next ()) (regexp_query_cursor backend ~from ~to_ env spec)
  in
  let last from to_ =
    let rec attempt start =
      match regexp_query_cursor backend ~from:start ~to_ env spec with
      | Error _ as error -> error
      | Ok next ->
        let rec scan previous =
          match next () with
          | None -> previous
          | Some _ as found -> scan found
        in
        let found = scan None in
        if start = from then Ok found
        else
          match found with
          | Some (match_ : regexp_match) when match_.span.from - start > 10 -> Ok found
          | _ -> attempt (max from (start - chunk_size))
    in
    attempt (max from (to_ - chunk_size))
  in
  let wrap current wrapped =
    match current with Ok None -> wrapped () | _ -> current
  in
  match direction with
  | Forward -> wrap (first selection.to_ length) (fun () -> first 0 selection.from)
  | Backward -> wrap (last 0 selection.from) (fun () -> last selection.to_ length)
