(* From @codemirror/legacy-modes 6.5.5, mode/yaml.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type delimiter = Colon of { index : int; whitespace : int } | Boundary of int

type key_search = {
  text : Text.t;
  mutable whitespace : (int * int) option;
  mutable leading : (int * delimiter) option;
  mutable body : (int * delimiter) option;
}

type state = {
  mutable pair : bool;
  mutable pair_start : bool;
  mutable key_col : int;
  mutable inline_pairs : int;
  mutable inline_list : int;
  mutable literal : bool;
  mutable escaped : bool;
  mutable key_search : key_search option;
}

let document_start = Mode.text "---"
let document_end = Mode.text "..."
let keywords = [ "true"; "false"; "on"; "off"; "yes"; "no" ]
let space = Stream.is_whitespace_code_unit

let unit_at text index =
  if index >= 0 && index < Text.length text then Text.get text index else -1

let rec scan text predicate index =
  if predicate (unit_at text index) then scan text predicate (index + 1)
  else index

let lower unit = if unit >= 65 && unit <= 90 then unit + 32 else unit
let digit unit = unit >= 48 && unit <= 57

let word unit =
  let unit = lower unit in
  digit unit || (unit >= 97 && unit <= 122) || unit = 95

let reference_end text start =
  let rec loop index previous stop =
    let unit = unit_at text index in
    let stop = if word previous <> word unit then index else stop in
    if word unit || unit = 45 || unit = 46 then loop (index + 1) unit stop
    else stop
  in
  match unit_at text start with
  | 38 | 42 ->
      let first = unit_at text (start + 1) in
      if word first || first = 45 || first = 46 then
        loop (start + 2) first start
      else start
  | _ -> start

let number_end text pairs start =
  let first = if unit_at text start = 45 then start + 1 else start in
  let number_unit unit = digit unit || unit = 46 || unit = 44 in
  if pairs = 0 then
    let stop = scan text number_unit first in
    let ending = if space (unit_at text stop) then stop + 1 else stop in
    if stop > first && ending = Text.length text then ending else start
  else if pairs < 0 then start
  else
    let followed_by_separator index =
      match unit_at text index with 44 | 125 -> true | _ -> false
    in
    let rec loop index best =
      if number_unit (unit_at text index) then
        let next = index + 1 in
        let best = if followed_by_separator next then next else best in
        loop next best
      else if space (unit_at text index) && followed_by_separator (index + 1)
      then index + 1
      else best
    in
    if number_unit (unit_at text first) then loop first start else start

let is_keyword text start =
  let length = Text.length text - start in
  let matches keyword =
    let rec equal index =
      index = length
      || lower (Text.get text (start + index)) = Char.code keyword.[index]
         && equal (index + 1)
    in
    String.length keyword = length && equal 0
  in
  List.exists matches keywords

let line_search state text =
  match state.key_search with
  | Some search when search.text == text -> search
  | _ ->
      let search = { text; whitespace = None; leading = None; body = None } in
      state.key_search <- Some search;
      search

let skip_leading search start =
  match search.whitespace with
  | Some (from, stop) when from <= start && start <= stop -> stop
  | _ ->
      let stop = scan search.text space start in
      search.whitespace <- Some (start, stop);
      stop

let delimiter_index = function Colon { index; _ } | Boundary index -> index

let find_delimiter text cached from =
  match cached with
  | Some (start, delimiter)
    when start <= from && from <= delimiter_index delimiter ->
      cached
  | _ ->
      let rec loop index whitespace =
        match unit_at text index with
        | -1 | 35 -> Boundary index
        | 58
          when index + 1 = Text.length text || space (unit_at text (index + 1))
          ->
            Colon { index; whitespace }
        | unit ->
            let next = index + 1 in
            loop next (if space unit then whitespace else next)
      in
      Some (from, loop from from)

let trim_delimiter from = function
  | Some (_, Colon { whitespace; _ }) -> Some (max from whitespace)
  | _ -> None

let key_prefix_end text first =
  match unit_at text first with
  | -1 | 35 -> first
  | 44 | 91 | 93 | 123 | 125 | 38 | 42 | 33 | 124 | 62 | 39 | 34 | 37 | 64 | 96
    ->
      let next = unit_at text (first + 1) in
      if next = -1 || space next || next = 39 || next = 34 || next = 58 then
        first
      else first + 2
  | _ -> first + 1

let key_end state text start =
  (* The regexp first takes all leading whitespace, then one mandatory
     prefix. On backtracking, the last leading space can be that prefix.
     Cache both scans so a run of unstyled fallback tokens shares lookahead. *)
  let search = line_search state text in
  let first = skip_leading search start in
  let prefix_end = key_prefix_end text first in
  let stop =
    if prefix_end = first then None
    else (
      search.body <- find_delimiter text search.body prefix_end;
      trim_delimiter prefix_end search.body)
  in
  match stop with
  | Some _ -> stop
  | None when first > start ->
      search.leading <- find_delimiter text search.leading first;
      trim_delimiter first search.leading
  | None -> None

let reset_pair state =
  state.key_col <- 0;
  state.pair <- false;
  state.pair_start <- false

let token stream state =
  let text = Stream.string stream in
  let start = Stream.pos stream in
  let first = unit_at text start in
  let escaped = state.escaped in
  state.escaped <- false;
  let consume stop style =
    Stream.set_pos stream stop;
    Some style
  in
  let to_end style = consume (Text.length text) style in
  let list_item_end () =
    let dash = skip_leading (line_search state text) start in
    if unit_at text dash = 45 && space (unit_at text (dash + 1)) then
      Some (scan text space (dash + 2))
    else None
  in
  let key_or_plain () =
    let key = if state.pair then None else key_end state text start in
    match key with
    | Some stop ->
        state.pair <- true;
        state.key_col <- Stream.indentation stream;
        consume stop "atom"
    | None when state.pair && first = 58 ->
        state.pair_start <- true;
        consume (scan text space (start + 1)) "meta"
    | None ->
        state.pair_start <- false;
        state.escaped <- first = 92;
        ignore (Stream.next stream);
        None
  in
  let pair_value () =
    let first_value = scan text space start in
    match unit_at text first_value with
    | 124 | 62 ->
        state.literal <- true;
        consume (scan text space (first_value + 1)) "meta"
    | _ ->
        let reference = reference_end text first_value in
        if reference > first_value then consume reference "variable"
        else
          let number = number_end text state.inline_pairs first_value in
          if number > first_value then consume number "number"
          else if is_keyword text start then to_end "keyword"
          else key_or_plain ()
  in
  let inline_token () =
    match first with
    | 123 ->
        state.inline_pairs <- state.inline_pairs + 1;
        consume (start + 1) "meta"
    | 125 ->
        state.inline_pairs <- state.inline_pairs - 1;
        consume (start + 1) "meta"
    | 91 ->
        state.inline_list <- state.inline_list + 1;
        consume (start + 1) "meta"
    | 93 ->
        state.inline_list <- state.inline_list - 1;
        consume (start + 1) "meta"
    | 44 when state.inline_list > 0 && not escaped -> consume (start + 1) "meta"
    | 44 when state.inline_pairs > 0 && not escaped ->
        reset_pair state;
        consume (start + 1) "meta"
    | _ -> if state.pair_start then pair_value () else key_or_plain ()
  in
  let result =
    if first = 35 && (start = 0 || space (unit_at text (start - 1))) then
      to_end "comment"
    else if first = 39 || first = 34 then
      let stop =
        scan text (fun unit -> unit <> -1 && unit <> first) (start + 1)
      in
      consume (min (Text.length text) (stop + 1)) "string"
    else if state.literal && Stream.indentation stream > state.key_col then
      to_end "string"
    else (
      state.literal <- false;
      if Stream.sol stream then (
        reset_pair state;
        if
          Stream.match_string stream document_start
          || Stream.match_string stream document_end
        then Some "def"
        else
          match list_item_end () with
          | Some stop -> consume stop "meta"
          | None -> inline_token ())
      else inline_token ())
  in
  if Stream.eol stream then state.key_search <- None;
  result

let yaml =
  Mode.Parser.create ~name:"yaml" ~language_data:(Mode.data ~line:"#" [])
    ~start_state:(fun _ ->
      {
        pair = false;
        pair_start = false;
        key_col = 0;
        inline_pairs = 0;
        inline_list = 0;
        literal = false;
        escaped = false;
        key_search = None;
      })
    ~copy_state:(fun state -> { state with key_search = None })
    token
