(* Ported from @codemirror/legacy-modes 6.5.5, mode/cypher.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type bracket = Paren | Square | Brace

type lexeme =
  | Quoted
  | Open of bracket
  | Close of bracket
  | Dot
  | Punctuation
  | Comment
  | Operator
  | Atom
  | Builtin
  | Predicate
  | Keyword
  | Variable

let lowercase_ascii code =
  if code >= 0x41 && code <= 0x5a then code + 0x20 else code

let add_to_hash hash code = ((hash * 31) + lowercase_ascii code) land 0xffff

(* Index the ASCII vocabulary once. Check collisions against the line's
   UTF-16 units so that classifying a token needs no string conversion. *)
let words, max_word_length =
  let words = Hashtbl.create 256 in
  let max_length = ref 0 in
  let add style group =
    String.split_on_char ' ' group
    |> List.iter (fun word ->
        let length = String.length word in
        max_length := max !max_length length;
        let hash =
          String.fold_left
            (fun hash ch -> add_to_hash hash (Char.code ch))
            0 word
        in
        let bucket = Option.value (Hashtbl.find_opt words hash) ~default:[] in
        Hashtbl.replace words hash ((word, style) :: bucket))
  in
  add Keyword
    "as asc ascending assert by case commit constraint create csv cypher \
     delete desc descending detach distinct drop else end ends explain false \
     fieldterminator foreach from headers in index is join limit load match \
     merge null on optional order periodic profile remove return scan set skip \
     start starts then true union unique unwind using when where with call \
     yield";
  add Keyword
    "access active assign all alter as catalog change copy create constraint \
     constraints current database databases dbms default deny drop element \
     elements exists from grant graph graphs if index indexes label labels \
     management match name names new node nodes not of on or password \
     populated privileges property read relationship relationships remove \
     replace required revoke role roles set show start status stop suspended \
     to traverse type types user users with write";
  add Predicate "all and any contains exists has in none not or single xor";
  add Builtin
    "abs acos allshortestpaths asin atan atan2 avg ceil coalesce collect cos \
     cot count degrees e endnode exp extract filter floor haversin head id \
     keys labels last left length log log10 lower ltrim max min node nodes \
     percentilecont percentiledisc pi radians rand range reduce rel \
     relationship relationships replace reverse right round rtrim shortestpath \
     sign sin size split sqrt startnode stdev stdevp str substring sum tail \
     tan timestamp tofloat toint tostring trim type upper";
  (words, !max_length)

let rec hash_word line index stop hash =
  if index = stop then hash
  else hash_word line (index + 1) stop (add_to_hash hash (Text.get line index))

let rec matches_word line start word offset =
  offset = String.length word
  || lowercase_ascii (Text.get line (start + offset))
     = Char.code (String.get word offset)
     && matches_word line start word (offset + 1)

let rec find_word line start width = function
  | [] -> Variable
  | (word, style) :: rest ->
      if String.length word = width && matches_word line start word 0 then style
      else find_word line start width rest

let slice_index length pos =
  if pos < 0 then max 0 (length + pos) else min pos length

let classify_word line start stop =
  let length = Text.length line in
  let start = slice_index length start in
  let stop = slice_index length stop in
  let width = stop - start in
  if width <= 0 || width > max_word_length then Variable
  else
    match Hashtbl.find_opt words (hash_word line start stop 0) with
    | None -> Variable
    | Some bucket -> find_word line start width bucket

let is_operator = function
  | 0x2a | 0x2b | 0x2d | 0x3c | 0x3e | 0x3d | 0x26 | 0x7c | 0x7e | 0x25 | 0x5e
    ->
      true
  | _ -> false

let is_word code =
  let lower = lowercase_ascii code in
  (lower >= 0x61 && lower <= 0x7a)
  || (code >= 0x30 && code <= 0x39)
  || code = 0x5f

let is_atom code = code = 0x2d || is_word code

let rec skip_while line length accept index =
  if index < length && accept (Text.get line index) then
    skip_while line length accept (index + 1)
  else index

let rec quote_end line length quote index fallback =
  if index = length then fallback
  else
    match Text.get line index with
    | code when code = quote -> index + 1
    | 0x0a | 0x0d | 0x2028 | 0x2029 -> fallback
    | _ -> quote_end line length quote (index + 1) fallback

let token_base stream =
  let line = Stream.string stream in
  let length = Text.length line in
  let start = Stream.pos stream in
  let next = if start < length then start + 1 else start in
  let code = if start >= 0 && start < length then Text.get line start else -1 in
  Stream.set_pos stream next;
  match code with
  | 0x22 | 0x27 ->
      Stream.set_pos stream (quote_end line length code next next);
      Quoted
  | 0x28 -> Open Paren
  | 0x29 -> Close Paren
  | 0x5b -> Open Square
  | 0x5d -> Close Square
  | 0x7b -> Open Brace
  | 0x7d -> Close Brace
  | 0x2e -> Dot
  | 0x2c | 0x3b -> Punctuation
  | 0x2f when next < length && Text.get line next = 0x2f ->
      Stream.skip_to_end stream;
      Comment
  | code when is_operator code ->
      Stream.set_pos stream (skip_while line length is_operator next);
      Operator
  | _ ->
      let stop =
        if next < 0 then next else skip_while line length is_word next
      in
      if stop >= 0 && stop < length && Text.get line stop = 0x3a then (
        Stream.set_pos stream (skip_while line length is_atom (stop + 1));
        Atom)
      else (
        Stream.set_pos stream stop;
        classify_word line (Stream.start stream) stop)

type context_kind = Bracket of bracket | Pattern
type alignment = Pending of int | Unaligned | Aligned of int

type context = {
  kind : context_kind;
  previous : context option;
  indent : int;
  mutable alignment : alignment;
}

type state = { mutable context : context option; mutable line_indent : int }

let push_context stream state kind =
  state.context <-
    Some
      {
        kind;
        previous = state.context;
        indent = state.line_indent;
        alignment = Pending (Stream.column stream);
      }

let pop_context state context =
  state.line_indent <- context.indent;
  state.context <- context.previous

let rec pop_patterns state =
  match state.context with
  | Some ({ kind = Pattern; _ } as context) ->
      pop_context state context;
      pop_patterns state
  | _ -> ()

let align_bracket state lexeme =
  match state.context with
  | Some ({ kind = Bracket _; alignment = Pending col; _ } as context)
    when lexeme <> Comment ->
      context.alignment <- Aligned col
  | _ -> ()

let update_context stream state = function
  | Open bracket -> push_context stream state (Bracket bracket)
  | Close closer -> (
      pop_patterns state;
      match state.context with
      | Some ({ kind = Bracket expected; _ } as context) when expected = closer
        ->
          pop_context state context
      | _ -> ())
  | Dot -> (
      match state.context with
      | Some ({ kind = Pattern; _ } as context) -> pop_context state context
      | _ -> ())
  | Atom | Quoted | Variable -> (
      match state.context with
      | Some { kind = Bracket (Square | Brace); _ } ->
          push_context stream state Pattern
      | Some
          ({ kind = Pattern; alignment = Pending _ | Unaligned; _ } as context)
        ->
          context.alignment <- Aligned (Stream.column stream)
      | _ -> ())
  | _ -> ()

let style = function
  | Quoted -> Some "string"
  | Open _ | Close _ | Dot | Punctuation -> Some "punctuation"
  | Comment -> Some "comment"
  | Operator -> None
  | Atom -> Some "atom"
  | Builtin -> Some "builtin"
  | Predicate -> Some "def"
  | Keyword -> Some "keyword"
  | Variable -> Some "variable"

let token stream state =
  if Stream.sol stream then (
    (match state.context with
    | Some ({ alignment = Pending _; _ } as context) ->
        context.alignment <- Unaligned
    | _ -> ());
    state.line_indent <- Stream.indentation stream);
  if Stream.eat_space stream then None
  else
    let lexeme = token_base stream in
    align_bracket state lexeme;
    update_context stream state lexeme;
    style lexeme

let rec without_patterns = function
  | Some { kind = Pattern; previous; _ } -> without_patterns previous
  | context -> context

let indent state after ~unit_width =
  let closer =
    if Text.length after = 0 then None
    else
      match Text.get after 0 with
      | 0x29 -> Some Paren
      | 0x5d -> Some Square
      | 0x7d -> Some Brace
      | _ -> None
  in
  let context =
    match closer with
    | Some (Square | Brace) -> without_patterns state.context
    | _ -> state.context
  in
  match context with
  | None -> Some 0
  | Some { kind; alignment; indent; _ } ->
      let closing =
        match (kind, closer) with
        | Bracket bracket, Some closer -> bracket = closer
        | _ -> false
      in
      Some
        (match alignment with
        | Aligned col -> col + if closing then 0 else 1
        | Pending _ | Unaligned -> indent + if closing then 0 else unit_width)

(* The upstream mode uses StreamLanguage's default shallow copy. Context
   alignment is shared even though each state has its own stack head. *)
let copy_state state =
  { context = state.context; line_indent = state.line_indent }

let cypher =
  Mode.Parser.create ~name:"cypher"
    ~start_state:(fun _ -> { context = None; line_indent = 0 })
    ~copy_state ~indent token
