module Utf16 = struct
  type t = {
    units : int array;
    offset : int;
    length : int;
    prepared : Regexp_engine.input option Atomic.t;
  }

  let view units offset length =
    { units; offset; length; prepared = Atomic.make None }

  let own units = view units 0 (Array.length units)

  let of_code_units units =
    let units = Array.copy units in
    if Array.exists (fun unit -> unit < 0 || unit > 0xffff) units then
      invalid_arg "Codemirror_regexp.Utf16.of_code_units";
    own units

  let init length get =
    own (Array.init length (fun i ->
        let unit = get i in
        if unit < 0 || unit > 0xffff then
          invalid_arg "Codemirror_regexp.Utf16.init";
        unit))

  let to_code_units text = Array.sub text.units text.offset text.length
  let length text = text.length
  let get text index = text.units.(text.offset + index)

  let equal left right =
    let rec loop i =
      i = left.length || (get left i = get right i && loop (i + 1))
    in
    left.length = right.length
    && ((left.units == right.units && left.offset = right.offset) || loop 0)

  let compare left right =
    let common_length = min left.length right.length in
    let rec loop i =
      if i = common_length then Int.compare left.length right.length
      else
        let order = Int.compare (get left i) (get right i) in
        if order = 0 then loop (i + 1) else order
    in
    loop 0

  let sub text ~start ~stop =
    if start < 0 || stop < start || stop > text.length then
      invalid_arg "Codemirror_regexp.Utf16.sub";
    if start = 0 && stop = text.length then text
    else view text.units (text.offset + start) (stop - start)

  let source_units text =
    if text.length = Array.length text.units then text.units
    else to_code_units text

  let blit_to text start dst offset count =
    Array.blit text.units (text.offset + start) dst offset count

  let prepare text =
    match Atomic.get text.prepared with
    | Some input -> input
    | None ->
        let input =
          Regexp_engine.prepare text.units ~start:text.offset ~length:text.length
        in
        ignore (Atomic.compare_and_set text.prepared None (Some input));
        input
end

type t = {
  engine : Regexp_engine.t;
  global : bool;
  sticky : bool;
  unicode : bool;
}

type span = { start : int; stop : int }

type match_ = {
  whole : span;
  captures : span option array;
  named : (Utf16.t * span option) list option;
}

type compile_error =
  | Invalid_flag of char
  | Duplicate_flag of char
  | Conflicting_unicode_flags
  | Invalid_pattern of string

exception Execution_error of string

let validate_flags flags =
  let rec loop seen index =
    if index = String.length flags then
      if String.contains seen 'u' && String.contains seen 'v' then
        Error Conflicting_unicode_flags
      else Ok ()
    else
      let flag = flags.[index] in
      if not (String.contains "dgimsuvy" flag) then Error (Invalid_flag flag)
      else if String.contains seen flag then Error (Duplicate_flag flag)
      else loop (seen ^ String.make 1 flag) (index + 1)
  in
  loop "" 0

let compile ?(flags = "") source =
  match validate_flags flags with
  | Error error -> Error error
  | Ok () -> (
      match Regexp_engine.compile (Utf16.source_units source) flags with
      | Error message -> Error (Invalid_pattern message)
      | Ok engine ->
          Ok
            {
              engine;
              global = String.contains flags 'g';
              sticky = String.contains flags 'y';
              unicode = String.contains flags 'u' || String.contains flags 'v';
            })

let span matched = matched.whole
let capture_count matched = Array.length matched.captures - 1

let capture matched index =
  if index < 0 || index > capture_count matched then None
  else matched.captures.(index)

let named_captures matched = matched.named

let match_prepared regexp ~length prepare start =
  if start > length then None
  else
    match Regexp_engine.exec regexp.engine (prepare ()) start with
    | Error message -> raise (Execution_error message)
    | Ok None -> None
    | Ok (Some (positions, named)) ->
        let range (start, stop) = { start; stop } in
        let captures = Array.map (Option.map range) positions in
        let whole =
          match captures.(0) with
          | Some whole -> whole
          | None -> raise (Execution_error "missing whole-match range")
        in
        let named =
          Option.map
            (List.map (fun (name, position) ->
                 (Utf16.own name, Option.map range position)))
            named
        in
        Some { whole; captures; named }

let match_from regexp input =
  match_prepared regexp ~length:(Utf16.length input) (fun () -> Utf16.prepare input)

let exec_using regexp match_at last_index =
  if regexp.global || regexp.sticky then
    let matched = match_at (max 0 last_index) in
    let next_index =
      match matched with None -> 0 | Some matched -> matched.whole.stop
    in
    (matched, next_index)
  else (match_at 0, last_index)

let exec ?(last_index = 0) regexp input =
  exec_using regexp (match_from regexp input) last_index

let exec_suffix ?(last_index = 0) regexp input ~start =
  let length = Utf16.length input - start in
  if start < 0 || length < 0 then invalid_arg "Codemirror_regexp.exec_suffix";
  if start = 0 then exec ~last_index regexp input
  else
    let prepare () = Regexp_engine.slice (Utf16.prepare input) ~start ~length in
    exec_using regexp (match_prepared regexp ~length prepare) last_index

let advance_index regexp input index =
  let length = Utf16.length input in
  if index < 0 || index > length then
    invalid_arg "Codemirror_regexp.advance_index";
  let is_high_surrogate unit = unit >= 0xd800 && unit <= 0xdbff in
  let is_low_surrogate unit = unit >= 0xdc00 && unit <= 0xdfff in
  if
    regexp.unicode && index + 1 < length
    && is_high_surrogate (Utf16.get input index)
    && is_low_surrogate (Utf16.get input (index + 1))
  then index + 2
  else index + 1

let find_all ?(from = 0) regexp input =
  let rec next index () =
    match match_from regexp input index with
    | None -> Seq.Nil
    | Some matched ->
        let { start; stop } = matched.whole in
        let index =
          if start = stop then advance_index regexp input stop else stop
        in
        Seq.Cons (matched, next index)
  in
  next (max 0 from)

type substitution =
  | Literal of int * int
  | Capture of int
  | Named of int option
  | Prefix
  | Suffix

module Name_map = Map.Make (Utf16)

let parse_substitution matched replacement =
  let replacement_length = Utf16.length replacement in
  let names =
    Option.map
      (fun names ->
        List.fold_left
          (fun (index, lookup) (name, _) ->
            (index + 1, Name_map.add name index lookup))
          (0, Name_map.empty) names
        |> snd)
      matched.named
  in
  let named_lookup_used = ref false in
  let has_closing_bracket = ref true in
  let rec closing_bracket index =
    if index = replacement_length then (
      has_closing_bracket := false;
      None)
    else if Utf16.get replacement index = 0x3e then Some index
    else closing_bracket (index + 1)
  in
  let digit index =
    if index >= replacement_length then -1
    else
      let unit = Utf16.get replacement index in
      if unit >= 0x30 && unit <= 0x39 then unit - 0x30 else -1
  in
  let add_literal start stop tokens =
    if start < stop then Literal (start, stop) :: tokens else tokens
  in
  let count = capture_count matched in
  let rec scan literal index tokens =
    if index + 1 >= replacement_length then
      List.rev (add_literal literal replacement_length tokens)
    else if Utf16.get replacement index <> 0x24 then
      scan literal (index + 1) tokens
    else
      let emit length token =
        let next = index + length in
        scan next next (token :: add_literal literal index tokens)
      in
      match Utf16.get replacement (index + 1) with
      | 0x24 -> emit 2 (Literal (index, index + 1))
      | 0x26 -> emit 2 (Capture 0)
      | 0x60 -> emit 2 Prefix
      | 0x27 -> emit 2 Suffix
      | 0x3c -> (
          match names with
          | Some names when !has_closing_bracket -> (
              match closing_bracket (index + 2) with
              | None -> scan literal (index + 1) tokens
              | Some stop ->
                  let name = Utf16.sub replacement ~start:(index + 2) ~stop in
                  let group = Name_map.find_opt name names in
                  if Option.is_some group then named_lookup_used := true;
                  emit (stop - index + 1) (Named group))
          | _ -> scan literal (index + 1) tokens)
      | _ ->
          let first = digit (index + 1) in
          let second = digit (index + 2) in
          let both = (10 * first) + second in
          if first >= 0 && second >= 0 && both > 0 && both <= count then
            emit 3 (Capture both)
          else if first > 0 && first <= count then emit 2 (Capture first)
          else scan literal (index + 1) tokens
  in
  let tokens = scan 0 0 [] in
  (tokens, !named_lookup_used)

let replace regexp input replacement =
  let length = Utf16.length input in
  let segments = ref [] in
  let size = ref 0 in
  let append text start stop =
    if start < stop then (
      let count = stop - start in
      if count > Sys.max_array_length - !size then
        raise (Execution_error "regular expression replacement is too large");
      size := !size + count;
      segments := (text, start, count) :: !segments)
  in
  let append_substitution tokens named_lookup_used matched =
    let append_capture = function
      | None -> ()
      | Some { start; stop } -> append input start stop
    in
    let names =
      if named_lookup_used then
        match matched.named with
        | Some names -> Array.of_list names
        | None -> raise (Execution_error "missing named capture ranges")
      else [||]
    in
    List.iter
      (function
        | Literal (start, stop) -> append replacement start stop
        | Capture index -> append_capture (capture matched index)
        | Named None -> ()
        | Named (Some index) -> append_capture (snd names.(index))
        | Prefix -> append input 0 matched.whole.start
        | Suffix -> append input matched.whole.stop length)
      tokens
  in
  let matches =
    if regexp.global then find_all regexp input
    else
      match fst (exec regexp input) with
      | None -> Seq.empty
      | Some matched -> Seq.return matched
  in
  match matches () with
  | Seq.Nil -> input
  | Seq.Cons (first, rest) ->
      let tokens, named_lookup_used = parse_substitution first replacement in
      let replace_match previous matched =
        append input previous matched.whole.start;
        append_substitution tokens named_lookup_used matched;
        matched.whole.stop
      in
      let previous = Seq.fold_left replace_match (replace_match 0 first) rest in
      append input previous length;
      let result = Array.make !size 0 in
      ignore
        (List.fold_left
           (fun offset (text, start, count) ->
             Utf16.blit_to text start result offset count;
             offset + count)
           0 (List.rev !segments));
      Utf16.own result
