(* From @codemirror/legacy-modes 6.5.5, mode/toml.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type delimiter = Single | Double | Triple_single | Triple_double

type line_search = {
  text : Text.t;
  mutable missing_section_from : int option;
  mutable rejected_date : (int * int) option;
}

type state = {
  mutable delimiter : delimiter option;
  mutable lhs : bool;
  mutable array_depth : int;
  mutable search : line_search option;
}

let single = Mode.text "'"
let double = Mode.text "\""
let triple_single = Mode.text "'''"
let triple_double = Mode.text "\"\"\""
let close_bracket = Mode.text "]"
let bool_true = Mode.text "true"
let bool_false = Mode.text "false"

let unit_at text index =
  if index < Text.length text then Text.get text index else -1

let digit unit = unit >= 48 && unit <= 57

let rec scan text predicate index =
  if predicate (unit_at text index) then scan text predicate (index + 1)
  else index

let search state text =
  match state.search with
  | Some search when search.text == text -> search
  | _ ->
      let search =
        { text; missing_section_from = None; rejected_date = None }
      in
      state.search <- Some search;
      search

let opening_quote stream = function
  | 39 ->
      if Stream.match_string stream triple_single then Some Triple_single
      else (
        ignore (Stream.match_string stream single);
        Some Single)
  | 34 ->
      if Stream.match_string stream triple_double then Some Triple_double
      else (
        ignore (Stream.match_string stream double);
        Some Double)
  | _ -> None

let read_string stream state text delimiter =
  (* Direct code-unit scanning also handles a line terminator where
     upstream's dot-based fallback cannot advance. *)
  let quote, literal =
    match delimiter with
    | Single -> (39, single)
    | Double -> (34, double)
    | Triple_single -> (39, triple_single)
    | Triple_double -> (34, triple_double)
  in
  let length = Text.length text in
  let rec scan_string index =
    if index < length then
      let unit = Text.get text index in
      if unit = quote then (
        Stream.set_pos stream index;
        if Stream.match_string stream literal then state.delimiter <- None
        else scan_string (index + 1))
      else if unit = 92 then scan_string (min length (index + 2))
      else scan_string (index + 1)
    else Stream.skip_to_end stream
  in
  scan_string (Stream.pos stream);
  if state.lhs then Some "property" else Some "string"

let section stream state text start =
  let search = search state text in
  match search.missing_section_from with
  | Some from when from <= start -> false
  | _ ->
      if Stream.skip_to stream close_bracket then (
        let stop = Stream.pos stream + 1 in
        Stream.set_pos stream
          (if unit_at text stop = 93 then stop + 1 else stop);
        true)
      else (
        search.missing_section_from <- Some start;
        false)

let date text state start =
  let rec four_digits index =
    index = start + 4 || (digit (unit_at text index) && four_digits (index + 1))
  in
  if not (four_digits start) then start
  else
    let search = search state text in
    match search.rejected_date with
    | Some (from, stop) when from <= start && start < stop -> start
    | _ ->
        let date_unit unit =
          digit unit || unit = 45 || unit = 58 || unit = 46 || unit = 84
        in
        let stop = scan text date_unit (start + 4) in
        if unit_at text stop = 90 then stop + 1
        else (
          search.rejected_date <- Some (start, stop);
          start)

let number text start =
  let first = if unit_at text start = 45 then start + 1 else start in
  let integer_end = scan text digit first in
  if integer_end = first then start
  else if
    unit_at text integer_end = 46 && digit (unit_at text (integer_end + 1))
  then scan text digit (integer_end + 2)
  else integer_end

let token stream state =
  let text = Stream.string stream in
  let start = Stream.pos stream in
  let first = unit_at text start in
  if Option.is_none state.delimiter then
    state.delimiter <- opening_quote stream first;
  let consume stop style =
    Stream.set_pos stream stop;
    style
  in
  let result =
    match state.delimiter with
    | Some delimiter -> read_string stream state text delimiter
    | None ->
        if Stream.sol stream && state.array_depth = 0 then state.lhs <- true;
        if state.array_depth > 0 && first = 93 then (
          state.array_depth <- state.array_depth - 1;
          consume (start + 1) (Some "bracket"))
        else if state.lhs && first = 91 && section stream state text start then
          Some "atom"
        else if first = 35 then (
          Stream.skip_to_end stream;
          Some "comment")
        else if Stream.eat_space stream then None
        else if state.lhs then
          if first = 61 then (
            state.lhs <- false;
            consume (start + 1) None)
          else if first = -1 then None
          else
            let property_unit unit = unit <> -1 && unit <> 61 && unit <> 32 in
            consume (scan text property_unit (start + 1)) (Some "property")
        else
          let date_end = date text state start in
          if date_end > start then consume date_end (Some "atom")
          else if
            (first = 116 && Stream.match_string stream bool_true)
            || (first = 102 && Stream.match_string stream bool_false)
          then Some "atom"
          else if first = 91 then (
            state.array_depth <- state.array_depth + 1;
            consume (start + 1) (Some "bracket"))
          else
            let number_end = number text start in
            if number_end > start then consume number_end (Some "number")
            else if first <> -1 then consume (start + 1) None
            else None
  in
  if Stream.eol stream then state.search <- None;
  result

let toml =
  Mode.Parser.create ~name:"toml" ~language_data:(Mode.data ~line:"#" [])
    ~start_state:(fun _ ->
      { delimiter = None; lhs = true; array_depth = 0; search = None })
    ~copy_state:(fun state -> { state with search = None })
    token
