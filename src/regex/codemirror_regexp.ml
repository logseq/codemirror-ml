module Utf16 = struct
  type t = {
    units : int array;
    prepared : Regexp_engine.input option Atomic.t;
  }

  let own units = { units; prepared = Atomic.make None }

  let of_code_units units =
    let units = Array.copy units in
    if Array.exists (fun unit -> unit < 0 || unit > 0xffff) units then
      invalid_arg "Codemirror_regexp.Utf16.of_code_units";
    own units

  let to_code_units text = Array.copy text.units
  let length text = Array.length text.units
  let equal left right = left.units = right.units
  let get text index = text.units.(index)
  let sub text ~start ~stop = own (Array.sub text.units start (stop - start))

  let prepare text =
    match Atomic.get text.prepared with
    | Some input -> input
    | None ->
        let input = Regexp_engine.prepare text.units in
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
      match Regexp_engine.compile source.Utf16.units flags with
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

let match_from regexp input start =
  if start > Utf16.length input then None
  else
    match Regexp_engine.exec regexp.engine (Utf16.prepare input) start with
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

let exec ?(last_index = 0) regexp input =
  if regexp.global || regexp.sticky then
    let matched = match_from regexp input (max 0 last_index) in
    let next_index =
      match matched with None -> 0 | Some matched -> matched.whole.stop
    in
    (matched, next_index)
  else (match_from regexp input 0, last_index)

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

let replace regexp input replacement =
  let length = Utf16.length input in
  let replacement_length = Utf16.length replacement in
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
  let append_substitution matched =
    let append_capture = function
      | None -> ()
      | Some { start; stop } -> append input start stop
    in
    let rec closing_bracket index =
      if index = replacement_length then None
      else if Utf16.get replacement index = 0x3e then Some index
      else closing_bracket (index + 1)
    in
    let digit index =
      if index >= replacement_length then -1
      else
        let unit = Utf16.get replacement index in
        if unit >= 0x30 && unit <= 0x39 then unit - 0x30 else -1
    in
    let rec scan literal index =
      if index + 1 >= replacement_length then
        append replacement literal replacement_length
      else if Utf16.get replacement index <> 0x24 then scan literal (index + 1)
      else
        let emit count insert =
          append replacement literal index;
          insert ();
          scan (index + count) (index + count)
        in
        match Utf16.get replacement (index + 1) with
        | 0x24 -> emit 2 (fun () -> append replacement index (index + 1))
        | 0x26 -> emit 2 (fun () -> append_capture (Some matched.whole))
        | 0x60 -> emit 2 (fun () -> append input 0 matched.whole.start)
        | 0x27 -> emit 2 (fun () -> append input matched.whole.stop length)
        | 0x3c -> (
            match matched.named with
            | None -> scan literal (index + 1)
            | Some names -> (
                match closing_bracket (index + 2) with
                | None -> scan literal (index + 1)
                | Some stop ->
                    let name = Utf16.sub replacement ~start:(index + 2) ~stop in
                    let captured =
                      List.find_opt
                        (fun (key, _) -> Utf16.equal key name)
                        names
                    in
                    emit (stop - index + 1) (fun () ->
                        Option.iter
                          (fun (_, captured) -> append_capture captured)
                          captured)))
        | _ ->
            let first = digit (index + 1) in
            let second = digit (index + 2) in
            let both = (10 * first) + second in
            let count = capture_count matched in
            if first >= 0 && second >= 0 && both > 0 && both <= count then
              emit 3 (fun () -> append_capture (capture matched both))
            else if first > 0 && first <= count then
              emit 2 (fun () -> append_capture (capture matched first))
            else scan literal (index + 1)
    in
    scan 0 0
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
      let replace_match previous matched =
        append input previous matched.whole.start;
        append_substitution matched;
        matched.whole.stop
      in
      let previous = Seq.fold_left replace_match (replace_match 0 first) rest in
      append input previous length;
      let result = Array.make !size 0 in
      ignore
        (List.fold_left
           (fun offset (text, start, count) ->
             Array.blit text.Utf16.units start result offset count;
             offset + count)
           0 (List.rev !segments));
      Utf16.own result
