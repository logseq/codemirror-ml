(* Ported from CodeMirror legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Mode

type command_mode = Argument | Before_command | In_command | Postcondition
type state = { mutable label : bool; mutable command_mode : command_mode }

let digit unit = unit >= 0x30 && unit <= 0x39

let lower_ascii unit =
  if unit >= 0x41 && unit <= 0x5a then unit + 0x20 else unit

let letter unit =
  let unit = lower_ascii unit in
  unit >= 0x61 && unit <= 0x7a

let alphanumeric unit = digit unit || letter unit
let word unit = alphanumeric unit || unit = 0x5f
let variable_part unit = word unit || unit = 0x25

module Words = Set.Make (struct
  type t = Text.t

  let compare left right =
    let length = Text.length left in
    let by_length = Int.compare length (Text.length right) in
    let rec by_unit pos =
      if pos = length then 0
      else
        let cmp =
          Int.compare
            (lower_ascii (Text.get left pos))
            (lower_ascii (Text.get right pos))
        in
        if cmp = 0 then by_unit (pos + 1) else cmp
    in
    if by_length = 0 then by_unit 0 else by_length
end)

type vocabulary = { words : Words.t; max_length : int }

let vocabulary names =
  String.split_on_char ' ' names
  |> List.fold_left
       (fun { words; max_length } name ->
         {
           words = Words.add (text name) words;
           max_length = max max_length (String.length name);
         })
       { words = Words.empty; max_length = 0 }

let commands =
  vocabulary
    "break close do else for goto halt hang if job kill lock merge new open \
     quit read set tcommit trollback tstart use view write xecute b c d e f g \
     h i j k l m n o q r s tc tro ts u v w x"

let intrinsics =
  vocabulary
    "ascii char data ecode estack etrap extract find fnumber get horolog io \
     increment job justify length name next order piece qlength qsubscript \
     query quit random reverse select stack test text translate view x y a c d \
     e ec es et f fn g h i j l n na o p q ql qs r re s st t tr v z"

let at line pos = if pos < Text.length line then Text.get line pos else -1

let rec run line limit predicate pos =
  if pos < limit && predicate (Text.get line pos) then
    run line limit predicate (pos + 1)
  else pos

let match_word stream line start { words; max_length } =
  let limit = min (Text.length line) (start + max_length) in
  let stop = run line limit word start in
  if
    stop > start
    && (not (word (at line stop)))
    && Words.mem (Text.sub line start (stop - start)) words
  then (
    Stream.set_pos stream stop;
    true)
  else false

let optional_sign line pos =
  match at line pos with 0x2b | 0x2d -> pos + 1 | _ -> pos

let number_stop line start =
  let length = Text.length line in
  let digits = optional_sign line start in
  let stop = run line length digit digits in
  if stop = digits then start
  else
    let stop =
      if at line stop = 0x2e && digit (at line (stop + 1)) then
        run line length digit (stop + 2)
      else stop
    in
    match at line stop with
    | 0x45 | 0x65 ->
        let exponent = optional_sign line (stop + 1) in
        if digit (at line exponent) then run line length digit (exponent + 1)
        else stop
    | _ -> stop

let in_command = function Before_command | In_command -> true | _ -> false

let update_context stream state unit =
  if Stream.sol stream then (
    state.label <- true;
    state.command_mode <- Argument);
  if unit = 0x20 || unit = 0x09 then (
    state.label <- false;
    state.command_mode <-
      (match state.command_mode with
      | Argument | Before_command -> Before_command
      | In_command | Postcondition -> Argument))
  else if unit <> 0x2e && in_command state.command_mode then
    state.command_mode <- (if unit = 0x3a then Postcondition else In_command);
  if unit = 0x28 then state.label <- false

let token_base stream state =
  let line = Stream.string stream and start = Stream.pos stream in
  let unit = at line start in
  update_context stream state unit;
  let consume count style =
    Stream.set_pos stream (start + count);
    style
  in
  let consume_run from predicate style =
    Stream.set_pos stream (run line (Text.length line) predicate from);
    Some style
  in
  if unit = 0x3b then (
    Stream.skip_to_end stream;
    Some "comment")
  else
    let stop =
      if digit unit || unit = 0x2b || unit = 0x2d then number_stop line start
      else start
    in
    if stop > start then consume (stop - start) (Some "number")
    else if unit = 0x22 then
      (* Upstream skipTo starts at the opening quote, which it finds immediately. *)
      consume 1 (Some "string")
    else
      match (unit, at line (start + 1)) with
      | 0x27, (0x3d | 0x3e | 0x3c)
      | (0x3c | 0x3e), 0x3d
      | (0x5b | 0x28 | 0x29 | 0x7c), 0x5d ->
          (* The upstream double-operator regexp's bracket alternative is a
             character class followed by a literal closing bracket. *)
          consume 2 (Some "operator")
      | ( ( 0x2b | 0x2d | 0x2a | 0x2f | 0x26 | 0x23 | 0x21 | 0x5f | 0x3f | 0x5c
          | 0x3c | 0x3e | 0x3d | 0x27 | 0x5b | 0x5d ),
          _ ) ->
          consume 1 (Some "operator")
      | (0x2e | 0x2c | 0x3a), _ -> consume 1 None
      | (0x28 | 0x29), _ -> consume 1 (Some "bracket")
      | _ when unit < 0 -> Some "operator"
      | _
        when in_command state.command_mode
             && match_word stream line start commands ->
          Some "controlKeyword"
      | 0x24, _ when match_word stream line (start + 1) intrinsics ->
          Some "builtin"
      | _ when letter unit || unit = 0x25 ->
          consume_run (start + 1) alphanumeric "variable"
      | (0x24 | 0x5e), _ -> consume 1 (Some "builtin")
      | 0x40, _ -> consume 1 (Some "string.special")
      | _ when variable_part unit -> consume_run start variable_part "variable"
      | _ -> consume 1 (Some "error")

let token stream state =
  let style = token_base stream state in
  if state.label then Some "tag" else style

let mumps =
  Parser.create ~name:"mumps"
    ~start_state:(fun _ -> { label = false; command_mode = Argument })
    ~copy_state:(fun state ->
      { label = state.label; command_mode = state.command_mode })
    token
