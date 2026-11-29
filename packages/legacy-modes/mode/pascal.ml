(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type tokenizer = Base | Quoted of int | Parenthesized_comment | Braced_comment
type state = { mutable tokenizer : tokenizer }

let ascii = Char.code

let peek stream =
  if S.eol stream then -1 else T.get (S.string stream) (S.pos stream)

let next stream =
  let ch = peek stream in
  if ch >= 0 then S.set_pos stream (S.pos stream + 1);
  ch

let eat stream ch =
  if peek stream = ascii ch then (
    ignore (next stream);
    true)
  else false

let rec eat_while stream predicate =
  let ch = peek stream in
  if ch >= 0 && predicate ch then (
    ignore (next stream);
    eat_while stream predicate)

let digit n = n >= ascii '0' && n <= ascii '9'

let word n =
  digit n
  || n = ascii '_'
  || (n >= ascii 'A' && n <= ascii 'Z')
  || (n >= ascii 'a' && n <= ascii 'z')

let operator = function
  | 43 | 45 | 42 | 38 | 37 | 61 | 60 | 62 | 33 | 63 | 124 | 47 -> true
  | _ -> false

let keywords =
  let words =
    "absolute and array asm begin case const constructor destructor div do \
     downto else end file for function goto if implementation in inherited \
     inline interface label mod nil not object of operator or packed procedure \
     program record reintroduce repeat self set shl shr string then to type \
     unit until uses var while with xor as class dispinterface except exports \
     finalization finally initialization inline is library on out packed \
     property raise resourcestring threadvar try absolute abstract alias \
     assembler bitpacked break cdecl continue cppdecl cvar default deprecated \
     dynamic enumerator experimental export external far far16 forward generic \
     helper implements index interrupt iocheck local message name near \
     nodefault noreturn nostackframe oldfpccall otherwise overload override \
     pascal platform private protected public published read register \
     reintroduce result safecall saveregisters softfloat specialize static \
     stdcall stored strict unaligned unimplemented varargs virtual write"
  in
  Mode.regexp
    ("^(?:" ^ String.concat "|" (String.split_on_char ' ' words) ^ ")$")

let null = Mode.text "null"
let indent_on_input = Mode.regexp {|^\s*[{}]$|}

let rec scan stream state =
  match state.tokenizer with
  | Base -> (
      match next stream with
      | (34 | 39) as quote ->
          state.tokenizer <- Quoted quote;
          scan stream state
      | 40 when eat stream '*' ->
          state.tokenizer <- Parenthesized_comment;
          scan stream state
      | 123 ->
          state.tokenizer <- Braced_comment;
          scan stream state
      | 91 | 93 | 40 | 41 | 44 | 59 | 58 | 46 -> None
      | n when digit n ->
          eat_while stream (fun n -> word n || n = ascii '.');
          Some "number"
      | 47 when eat stream '/' ->
          S.skip_to_end stream;
          Some "comment"
      | n when operator n ->
          eat_while stream operator;
          Some "operator"
      | _ ->
          (* The upstream start state never sets startOfLine, so a leading
             '#' is classified by the ordinary word rule. *)
          eat_while stream (fun n -> word n || n = ascii '$');
          let text = S.current stream in
          if T.length text > 20 then Some "variable"
          else
            let text = Codemirror_unicode.Case.to_lowercase text in
            if Mode.test keywords text then Some "keyword"
            else if T.equal text null then Some "atom"
            else Some "variable")
  | Quoted quote ->
      let rec loop escaped =
        let ch = next stream in
        if ch = quote && not escaped then state.tokenizer <- Base
        else if ch < 0 then (if not escaped then state.tokenizer <- Base)
        else loop ((not escaped) && ch = ascii '\\')
      in
      loop false;
      Some "string"
  | Parenthesized_comment ->
      let rec loop star =
        let ch = next stream in
        if ch = ascii ')' && star then state.tokenizer <- Base
        else if ch >= 0 then loop (ch = ascii '*')
      in
      loop false;
      Some "comment"
  | Braced_comment ->
      eat_while stream (fun ch -> ch <> ascii '}');
      if eat stream '}' then state.tokenizer <- Base;
      Some "comment"

let pascal =
  Mode.Parser.create ~name:"pascal"
    ~start_state:(fun _ -> { tokenizer = Base })
    ~copy_state:(fun state -> { tokenizer = state.tokenizer })
    ~language_data:
      (Mode.data ~block:("(*", "*)")
         ~indent_on_input:(Mode.test indent_on_input)
         [])
    (fun stream state -> if S.eat_space stream then None else scan stream state)
