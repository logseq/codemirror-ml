(* Ported from @codemirror/legacy-modes 6.5.5, mode/solr.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type context = Base | Quoted
type state = { mutable context : context }

let operator = Some "operator"
let number = Some "number"
let string = Some "string"
let property = Some "propertyName"
let digit code = code >= 0x30 && code <= 0x39

let operator_char = function
  (* | ! + - * ? ~ ^ & *)
  | 0x7c | 0x21 | 0x2b | 0x2d | 0x2a | 0x3f | 0x7e | 0x5e | 0x26 -> true
  | _ -> false

let word_char = function
  (* Colon, brackets, double quote, and backslash. *)
  | 0x3a | 0x28 | 0x29 | 0x5b | 0x5d | 0x7b | 0x7d | 0x22 | 0x5c -> false
  | code -> not (operator_char code || Stream.is_whitespace_code_unit code)

let word_is line start stop literal =
  let rec equal index =
    start + index = stop
    || Text.get line (start + index) = Char.code literal.[index]
       && equal (index + 1)
  in
  stop - start = String.length literal && equal 0

let rec digits_end line stop index =
  if index < stop && digit (Text.get line index) then
    digits_end line stop (index + 1)
  else index

let rec skip_zeroes line index =
  if Text.get line index = 0x30 then skip_zeroes line (index + 1) else index

let rec trim_zeroes line stop =
  if Text.get line (stop - 1) = 0x30 then trim_zeroes line (stop - 1) else stop

let coefficient_of_digits line start stop point =
  let rec read index coefficient =
    if index = stop then coefficient
    else if index = point then read (index + 1) coefficient
    else
      let digit = Int64.of_int (Text.get line index - 0x30) in
      read (index + 1) Int64.(add (mul coefficient 10L) digit)
  in
  read start 0L

let decimal_float coefficient power =
  float_of_string (Int64.to_string coefficient ^ "e" ^ string_of_int power)

let compare_to_decimal value coefficient power =
  (* In the fixed-notation range the binary64 exponent of the least
     significant mantissa bit is at least -72. Formatting with 72 places
     therefore gives the exact decimal expansion for midpoint comparisons. *)
  let precision = 72 in
  let exact = Printf.sprintf "%.*f" precision value in
  let digits = Int64.to_string coefficient in
  let length = String.length digits in
  let point = length + power in
  let width = max 1 point in
  let order = Int.compare (String.length exact - precision - 1) width in
  if order <> 0 then order
  else
    let whole, fraction =
      if point <= 0 then ("0", String.make (-point) '0' ^ digits)
      else if point >= length then
        (digits ^ String.make (point - length) '0', "")
      else (String.sub digits 0 point, String.sub digits point (length - point))
    in
    String.compare exact
      (whole ^ "." ^ fraction
      ^ String.make (precision - String.length fraction) '0')

let canonical_decimal coefficient power =
  let value = decimal_float coefficient power in
  (* Floor and ceiling on the next coarser decimal grid bracket this decimal.
     If neither rounds to the same float, no shorter candidate can do so. *)
  let shorter = Int64.div coefficient 10L in
  let shorter_power = power + 1 in
  let rounds_to_value coefficient power =
    decimal_float coefficient power = value
  in
  let preferred_to neighbor direction =
    (not (rounds_to_value neighbor power))
    ||
    (* A same-width neighbor also round-trips. Compare against the exact
       midpoint and choose even on a tie. The bounded coefficient allows
       (coefficient + neighbor) * 5 to fit in an int64. *)
    let midpoint = Int64.(mul (add coefficient neighbor) 5L) in
    let order = compare_to_decimal value midpoint (power - 1) in
    if order = 0 then Int64.logand coefficient 1L = 0L
    else order * direction > 0
  in
  value < 1e21
  && (not (rounds_to_value shorter shorter_power))
  && (not (rounds_to_value (Int64.succ shorter) shorter_power))
  && preferred_to (Int64.pred coefficient) 1
  && preferred_to (Int64.succ coefficient) (-1)

let fixed_number line start stop =
  (* Sign characters split tokens. A canonical decimal word can contain at
     most 17 significant digits, with at most five leading fractional zeroes,
     and the fixed-notation integer part cannot exceed 21 digits. *)
  stop - start <= 24
  && digit (Text.get line start)
  &&
  let point = digits_end line stop start in
  let leading_zero = Text.get line start = 0x30 in
  let fractional = point < stop in
  if leading_zero && point - start <> 1 then false
  else if
    fractional
    && (Text.get line point <> 0x2e
       || digits_end line stop (point + 1) <> stop
       || Text.get line (stop - 1) = 0x30
       || point = stop - 1)
  then false
  else if leading_zero && not fractional then true
  else
    let first = if leading_zero then skip_zeroes line (point + 1) else start in
    let last = if fractional then stop else trim_zeroes line stop in
    let width = last - first - if fractional && first < point then 1 else 0 in
    let exponent = point - first - if first < point then 1 else 0 in
    exponent >= -6 && exponent < 21
    (* Up to 15 significant digits, decimal spacing exceeds the full
       binary64 rounding interval, so no competing decimal can round-trip. *)
    && (width <= 15
       || width <= 17
          && canonical_decimal
               (coefficient_of_digits line first last
                  (if fractional then point else stop))
               (exponent - width + 1))

let word_style line start stop length =
  let is = word_is line start stop in
  if is "OR" || is "AND" || is "NOT" || is "TO" then operator
  else if is "Infinity" || is "NaN" || fixed_number line start stop then number
  else if stop < length && Text.get line stop = 0x3a then property
  else string

let quoted_token stream state line length start =
  let rec scan position escaped =
    if position >= length then (
      Stream.set_pos stream position;
      state.context <- (if escaped then Quoted else Base))
    else
      let code = if position < 0 then -1 else Text.get line position in
      if code = 0x22 && not escaped then (
        Stream.set_pos stream (position + 1);
        state.context <- Base)
      else scan (position + 1) (code = 0x5c && not escaped)
  in
  scan start false;
  string

let rec word_end line length position =
  if position < length && word_char (Text.get line position) then
    word_end line length (position + 1)
  else position

let base_token stream state line length start =
  if start >= length then string
  else if start < 0 then (
    Stream.set_pos stream (start + 1);
    None)
  else
    let code = Text.get line start in
    let next = start + 1 in
    if code = 0x22 then quoted_token stream state line length next
    else if operator_char code then (
      let doubled =
        (code = 0x7c || code = 0x26)
        && next < length
        && Text.get line next = code
      in
      Stream.set_pos stream (if doubled then next + 1 else next);
      operator)
    else if word_char code then (
      let stop = word_end line length next in
      Stream.set_pos stream stop;
      word_style line start stop length)
    else (
      Stream.set_pos stream next;
      None)

let token stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let length = Text.length line in
    let start = Stream.pos stream in
    match state.context with
    | Base -> base_token stream state line length start
    | Quoted -> quoted_token stream state line length start

let solr =
  Mode.Parser.create ~name:"solr"
    ~start_state:(fun _ -> { context = Base })
    ~copy_state:(fun state -> { context = state.context })
    token
