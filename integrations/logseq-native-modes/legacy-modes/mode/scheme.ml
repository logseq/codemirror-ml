(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Double | Bar
type lexer = Base | Quoted of quote | Comment of int
type bracket = Paren | Square
type context = { bracket : bracket; indent : int }

type state = {
  mutable lexer : lexer;
  mutable stack : context list;
  mutable indentation : int;
  mutable commented : int option;
  mutable quoted : int option;
  mutable pending_comments : int list;
  mutable literal_comment : bool;
  mutable structural_bracket : bool;
}

module Words = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash word =
    let length = Text.length word in
    let hash = ref length in
    for i = 0 to min 11 (length - 1) do
      hash := !hash * 33 lxor Text.get word i
    done;
    !hash
end)

let keywords =
  String.split_on_char ' '
    "λ case-lambda call/cc class cond-expand define-class define-values \
     exit-handler field import inherit init-field interface let*-values \
     let-values let/ec mixin opt-lambda override protect provide public rename \
     require require-for-syntax syntax syntax-case syntax-error unit/sig \
     unless when with-syntax and begin call-with-current-continuation \
     call-with-input-file call-with-output-file case cond define define-syntax \
     define-macro defmacro delay do dynamic-wind else for-each if lambda let \
     let* let-syntax letrec letrec-syntax map or syntax-rules abs acos angle \
     append apply asin assoc assq assv atan boolean? caar cadr \
     call-with-input-file call-with-output-file call-with-values car cdddar \
     cddddr cdr ceiling char->integer char-alphabetic? char-ci<=? char-ci<? \
     char-ci=? char-ci>=? char-ci>? char-downcase char-lower-case? \
     char-numeric? char-ready? char-upcase char-upper-case? char-whitespace? \
     char<=? char<? char=? char>=? char>? char? close-input-port \
     close-output-port complex? cons cos current-input-port \
     current-output-port denominator display eof-object? eq? equal? eqv? eval \
     even? exact->inexact exact? exp expt #f floor force gcd imag-part \
     inexact->exact inexact? input-port? integer->char integer? \
     interaction-environment lcm length list list->string list->vector \
     list-ref list-tail list? load log magnitude make-polar make-rectangular \
     make-string make-vector max member memq memv min modulo negative? newline \
     not null-environment null? number->string number? numerator odd? \
     open-input-file open-output-file output-port? pair? peek-char port? \
     positive? procedure? quasiquote quote quotient rational? rationalize read \
     read-char real-part real? remainder reverse round \
     scheme-report-environment set! set-car! set-cdr! sin sqrt string \
     string->list string->number string->symbol string-append string-ci<=? \
     string-ci<? string-ci=? string-ci>=? string-ci>? string-copy string-fill! \
     string-length string-ref string-set! string<=? string<? string=? \
     string>=? string>? string? substring symbol->string symbol? #t tan \
     transcript-off transcript-on truncate values vector vector->list \
     vector-fill! vector-length vector-ref vector-set! with-input-from-file \
     with-output-to-file write write-char zero?"

let indent_keys =
  String.split_on_char ' '
    "define let letrec let* lambda define-macro defmacro let-syntax \
     letrec-syntax let-values let*-values define-syntax syntax-rules \
     define-values when unless"

let word_set words =
  let set = Words.create (List.length words) in
  List.iter (fun word -> Words.replace set (Mode.text word) ()) words;
  Words.mem set

let keyword = word_set keywords
let indent_key = word_set indent_keys
let at line pos = if pos < Text.length line then Text.get line pos else -1

let character_end line pos =
  let first = at line pos and second = at line (pos + 1) in
  if first < 0 then pos
  else if first >= 0xd800 && first <= 0xdbff && second >= 0xdc00 && second <= 0xdfff
  then pos + 2
  else pos + 1

let digit ch = ch >= 0x30 && ch <= 0x39
let lower ch = if ch >= 0x41 && ch <= 0x5a then ch + 0x20 else ch
let whitespace = Stream.is_whitespace_code_unit

let rec scan line pos accepts =
  if accepts (at line pos) then scan line (pos + 1) accepts else pos

let word ch =
  digit ch
  || (lower ch >= 0x61 && lower ch <= 0x7a)
  ||
  match ch with
  | 0x5f | 0x2d | 0x21 | 0x24 | 0x25 | 0x26 | 0x2a | 0x2b | 0x2e | 0x2f | 0x3a
  | 0x3c | 0x3d | 0x3e | 0x3f | 0x40 | 0x5e | 0x7e ->
      true
  | _ -> false

let expression_delimiter ch =
  ch = -1 || whitespace ch || ch = 0x28 || ch = 0x29 || ch = 0x5b || ch = 0x5d

let number_delimiter ch =
  ch = -1 || whitespace ch || ch = 0x28 || ch = 0x29 || ch = 0x3b || ch = 0x22

let number_start ch = digit ch || ch = 0x2e || ch = 0x2b || ch = 0x2d

type radix = Binary | Octal | Hexadecimal | Decimal

let digit_in radix ch =
  match radix with
  | Binary -> ch >= 0x30 && ch <= 0x31
  | Octal -> ch >= 0x30 && ch <= 0x37
  | Hexadecimal -> digit ch || (lower ch >= 0x61 && lower ch <= 0x66)
  | Decimal -> digit ch

let sign ch = ch = 0x2b || ch = 0x2d
let unsigned_start line pos = if sign (at line pos) then pos + 1 else pos
let placeholders line pos = scan line pos (( = ) 0x23)

let unsigned_real line pos radix =
  let get = at line and digits = digit_in radix in
  let integer = scan line pos digits in
  let point = 0x2e and slash = 0x2f in
  if
    integer = pos
    && (radix <> Decimal || get pos <> point || not (digit (get (pos + 1))))
  then None
  else
    let whole = placeholders line integer in
    if get whole = slash then
      let denominator = whole + 1 in
      let stop = scan line denominator digits in
      if stop = denominator then None else Some (placeholders line stop)
    else if radix <> Decimal then Some whole
    else
      let stop =
        if get whole <> point then whole
        else
          let fraction = whole + 1 in
          (* Digits may occur after a decimal point only before placeholders. *)
          let stop =
            if whole = integer then scan line fraction digits else fraction
          in
          placeholders line stop
      in
      match lower (get stop) with
      | 0x65 | 0x73 | 0x66 | 0x64 | 0x6c ->
          let exponent = unsigned_start line (stop + 1) in
          let last = scan line exponent digits in
          if last = exponent then Some stop else Some last
      | _ -> Some stop

let number line pos radix =
  let get = at line in
  let unsigned = unsigned_start line pos in
  let signed = unsigned <> pos in
  let boundary stop = if number_delimiter (get stop) then Some stop else None in
  let imaginary stop =
    if lower (get stop) = 0x69 then boundary (stop + 1) else None
  in
  match unsigned_real line unsigned radix with
  | None -> if signed then imaginary unsigned else None
  | Some stop -> (
      match lower (get stop) with
      | 0x40 ->
          Option.bind
            (unsigned_real line (unsigned_start line (stop + 1)) radix)
            boundary
      | ch when sign ch ->
          let next = stop + 1 in
          imaginary (Option.value ~default:next (unsigned_real line next radix))
      | 0x69 when signed -> imaginary stop
      | _ when (not signed) || radix <> Decimal -> boundary stop
      | _ -> None)

let exactness = function 0x65 | 0x69 -> true | _ -> false

let radix = function
  | 0x62 -> Some Binary
  | 0x6f -> Some Octal
  | 0x78 -> Some Hexadecimal
  | 0x64 -> Some Decimal
  | _ -> None

let prefix_number line pos =
  let at = at line in
  let exact = exactness (lower (at (pos + 1))) in
  let start = if exact then pos + 2 else pos in
  let base = if at start = 0x23 then radix (lower (at (start + 1))) else None in
  match base with
  | Some base -> (
      let start = start + 2 in
      let start =
        if (not exact) && at start = 0x23 && exactness (lower (at (start + 1)))
        then start + 2
        else start
      in
      match number line start base with
      | Some stop -> (stop, Some "number")
      | None -> (start, None))
  | None ->
      if exact && number_start (at start) then
        match number line start Decimal with
        | Some stop -> (stop, Some "number")
        | None -> (start, None)
      else (max start (pos + 1), None)

let opener = function 0x28 -> Some Paren | 0x5b -> Some Square | _ -> None

let pending_comment state =
  match state.pending_comments with
  | depth :: _ -> depth = List.length state.stack
  | [] -> false

let take_pending_comment state =
  match state.pending_comments with
  | depth :: rest when depth = List.length state.stack ->
      state.pending_comments <- rest;
      true
  | _ -> false

let open_bracket stream state line pos bracket =
  let after = pos + 1 in
  let key_end =
    scan line after (fun ch -> (not (expression_delimiter ch)) && ch <> 0x3b)
  in
  let column = Stream.column stream in
  let indent =
    if key_end > after && indent_key (Text.sub line after (key_end - after))
    then column + 2
    else
      let arg = scan line key_end whitespace in
      let ch = at line arg in
      if ch = -1 || ch = 0x3b then column + 1
      else column + arg - Stream.start stream
  in
  if take_pending_comment state && state.commented = None then
    state.commented <- Some 0;
  state.structural_bracket <- state.commented = None;
  state.stack <- { bracket; indent } :: state.stack;
  state.commented <- Option.map succ state.commented;
  state.quoted <- Option.map succ state.quoted;
  (after, Some "bracket")

let close_bracket state pos bracket =
  while take_pending_comment state do () done;
  state.structural_bracket <- state.commented = None;
  let style = ref "bracket" in
  (match state.stack with
  | context :: rest when context.bracket = bracket ->
      state.stack <- rest;
      let decrease kind = function
        | Some 1 ->
            style := kind;
            None
        | Some depth -> Some (depth - 1)
        | None -> None
      in
      state.commented <- decrease "comment" state.commented;
      state.quoted <- decrease "atom" state.quoted
  | _ -> ());
  (pos + 1, Some !style)

let base stream state line pos =
  let ch = at line pos and next_pos = pos + 1 in
  let next = at line next_pos in
  let datum style =
    if take_pending_comment state then Some "comment"
    else Some style
  in
  let default start =
    let stop = scan line start word in
    let style =
      if
        keyword
          (Text.sub line (Stream.start stream) (stop - Stream.start stream))
      then "builtin"
      else "variable"
    in
    (stop, datum style)
  in
  match ch with
  | -1 -> default pos
  | 0x22 ->
      state.lexer <- Quoted Double;
      state.literal_comment <- pending_comment state;
      (next_pos, datum "string")
  | 0x27 ->
      let stop =
        if opener next <> None then (
          if state.quoted = None then state.quoted <- Some 0;
          next_pos)
        else if pending_comment state then next_pos
        else scan line next_pos word
      in
      (stop, Some (if pending_comment state then "comment" else "atom"))
  | (0x60 | 0x2c) when pending_comment state ->
      let stop = if ch = 0x2c && next = 0x40 then next_pos + 1 else next_pos in
      (stop, Some "comment")
  | 0x7c ->
      state.lexer <- Quoted Bar;
      state.literal_comment <- pending_comment state;
      (next_pos, datum "symbol")
  | 0x5c -> default (character_end line next_pos)
  | 0x23 -> (
      match lower next with
      | 0x7c ->
          state.lexer <- Comment 1;
          (next_pos + 1, Some "comment")
      | 0x5c ->
          let literal = next_pos + 1 in
          let stop = character_end line literal in
          let stop = if word (at line literal) then scan line stop word else stop in
          (stop, datum "string.special")
      | 0x28 when pending_comment state -> (next_pos, Some "comment")
      | 0x75
        when at line (next_pos + 1) = 0x38 && at line (next_pos + 2) = 0x28 ->
          (next_pos + 2, if pending_comment state then Some "comment" else None)
      | 0x74 | 0x66 -> (next_pos + 1, datum "atom")
      | 0x3b ->
          state.pending_comments <- List.length state.stack :: state.pending_comments;
          (next_pos + 1, Some "comment")
      | _ ->
          let stop, style = prefix_number line pos in
          if pending_comment state && stop > next_pos then (stop, datum "number")
          else (stop, style))
  | ch when number_start ch -> (
      match number line pos Decimal with
      | Some stop -> (stop, datum "number")
      | None -> default pos)
  | 0x3b -> (Text.length line, Some "comment")
  | 0x28 -> open_bracket stream state line pos Paren
  | 0x5b -> open_bracket stream state line pos Square
  | 0x29 -> close_bracket state pos Paren
  | 0x5d -> close_bracket state pos Square
  | _ -> default next_pos

let quoted state line pos quote =
  let terminator, style =
    match quote with Double -> (0x22, "string") | Bar -> (0x7c, "symbol")
  in
  let style = if state.literal_comment then "comment" else style in
  let rec loop pos escaped =
    match at line pos with
    | -1 -> pos
    | ch when ch = terminator && not escaped ->
        state.lexer <- Base;
        state.literal_comment <- false;
        pos + 1
    | ch -> loop (pos + 1) ((not escaped) && ch = 0x5c)
  in
  (loop pos false, Some style)

let comment state line pos depth =
  let rec loop pos depth =
    match (at line pos, at line (pos + 1)) with
    | -1, _ ->
        state.lexer <- Comment depth;
        pos
    | 0x23, 0x7c -> loop (pos + 2) (depth + 1)
    | 0x7c, 0x23 when depth = 1 ->
        state.lexer <- Base;
        pos + 2
    | 0x7c, 0x23 -> loop (pos + 2) (depth - 1)
    | _ -> loop (pos + 1) depth
  in
  (loop pos depth, Some "comment")

let token stream state =
  state.structural_bracket <- false;
  if state.stack = [] && Stream.sol stream then
    state.indentation <- Stream.indentation stream;
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream and pos = Stream.pos stream in
    let stop, style =
      match state.lexer with
      | Base -> base stream state line pos
      | Quoted quote -> quoted state line pos quote
      | Comment depth -> comment state line pos depth
    in
    Stream.set_pos stream stop;
    match (state.commented, state.quoted) with
    | Some _, _ -> Some "comment"
    | _, Some _ -> Some "atom"
    | None, None -> style

let scheme =
  Mode.Parser.create ~name:"scheme"
    ~start_state:(fun _ ->
      {
        lexer = Base;
        stack = [];
        indentation = 0;
        commented = None;
        quoted = None;
        pending_comments = [];
        literal_comment = false;
        structural_bracket = false;
      })
    ~token_ends_in_bracket:(fun state -> state.structural_bracket)
    ~copy_state:(fun state -> { state with lexer = state.lexer })
    ~indent:(fun state _ ~unit_width:_ ->
      Some
        (match state.stack with
        | [] -> state.indentation
        | ctx :: _ -> ctx.indent))
    ~language_data:
      (Mode.data ~line:";;" ~close_brackets:[ "("; "["; "{"; "\"" ] [])
    token
