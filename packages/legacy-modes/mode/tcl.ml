(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text
module Case = Codemirror_unicode.Case

type tokenizer = Base | Quoted of int | Comment | Unparsed
type lookahead = { line : T.t; from : int; target : int option }

type state = {
  mutable tokenizer : tokenizer;
  mutable before_params : bool;
  mutable in_params : bool;
  mutable quote_lookahead : lookahead option;
}

let ascii = Char.code
let unit line index = if index < T.length line then T.get line index else -1
let peek stream = unit (S.string stream) (S.pos stream)

let next stream =
  let ch = peek stream in
  if ch >= 0 then S.set_pos stream (S.pos stream + 1);
  ch

let eat stream char =
  if peek stream = ascii char then (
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
  | 43 | 45 | 42 | 38 | 37 | 61 | 60 | 62 | 33 | 63 | 94 | 47 | 124 -> true
  | _ -> false

let members names =
  Mode.regexp
    ("^(?:" ^ String.concat "|" (String.split_on_char ' ' names) ^ ")$")

let keywords =
  members
    "Tcl safe after append array auto_execok auto_import auto_load \
     auto_mkindex auto_mkindex_old auto_qualify auto_reset bgerror binary \
     break catch cd close concat continue dde eof encoding error eval exec \
     exit expr fblocked fconfigure fcopy file fileevent filename filename \
     flush for foreach format gets glob global history http if incr info \
     interp join lappend lindex linsert list llength load lrange lreplace \
     lsearch lset lsort memory msgcat namespace open package parray pid \
     pkg::create pkg_mkIndex proc puts pwd re_syntax read regex regexp \
     registry regsub rename resource return scan seek set socket source split \
     string subst switch tcl_endOfWord tcl_findLibrary tcl_startOfNextWord \
     tcl_wordBreakAfter tcl_startOfPreviousWord tcl_wordBreakBefore tcltest \
     tclvars tell time trace unknown unset update uplevel upvar variable vwait"

let functions =
  members "if elseif else and not or eq ne in ni for foreach while switch"

let raw_open stream =
  let line = S.string stream in
  let rec space index =
    if unit line index = ascii ' ' then space (index + 1) else index
  in
  let first = space (S.pos stream) in
  if unit line first <> ascii '[' then false
  else
    let second = space (first + 1) in
    if unit line second <> ascii '[' then false
    else (
      S.set_pos stream (second + 1);
      true)

let slash_quote = Mode.text "/\"/"

let skip_to_slash_quote stream state =
  (* Upstream passes a RegExp to String.indexOf, which searches for its
     string representation. Reuse lookahead between quotes on this line. *)
  let line = S.string stream and from = S.pos stream in
  match state.quote_lookahead with
  | Some cached
    when cached.line == line && cached.from <= from
         && Option.fold ~none:true
              ~some:(fun target -> target >= from)
              cached.target ->
      Option.iter (S.set_pos stream) cached.target
  | _ ->
      let target =
        if S.skip_to stream slash_quote then Some (S.pos stream) else None
      in
      state.quote_lookahead <- Some { line; from; target }

let rec scan stream state =
  match state.tokenizer with
  | Base -> (
      let before_params = state.before_params in
      state.before_params <- false;
      match next stream with
      | (34 | 39) as ch when state.in_params ->
          state.tokenizer <- Quoted ch;
          scan stream state
      | 40 ->
          if before_params then state.in_params <- true;
          None
      | 41 ->
          state.in_params <- false;
          None
      | 91 | 93 | 123 | 125 | 44 | 59 | 46 -> None
      | n when digit n ->
          eat_while stream (fun n -> word n || n = ascii '.');
          Some "number"
      | 35 ->
          if eat stream '*' then (
            state.tokenizer <- Comment;
            scan stream state)
          else if raw_open stream then (
            state.tokenizer <- Unparsed;
            scan stream state)
          else (
            S.skip_to_end stream;
            Some "comment")
      | 34 ->
          skip_to_slash_quote stream state;
          Some "comment"
      | 36 ->
          eat_while stream (fun n ->
              word n
              || n = ascii '$'
              || n = ascii '.'
              || n = ascii '{'
              || n = ascii ':');
          eat_while stream (fun n -> n = ascii '}');
          state.before_params <- true;
          Some "builtin"
      | n when operator n ->
          eat_while stream operator;
          Some "comment"
      | _ ->
          eat_while stream (fun n ->
              word n
              || n = ascii '$'
              || n = ascii '{'
              || n = ascii '}'
              || n >= 0xa1);
          let token = S.current stream in
          if T.length token > 32 then None
          else
            let token = Case.to_lowercase token in
            if Mode.test keywords token then Some "keyword"
            else if Mode.test functions token then (
              state.before_params <- true;
              Some "keyword")
            else None)
  | Quoted quote ->
      let rec loop escaped =
        let ch = next stream in
        if ch = quote && not escaped then state.tokenizer <- Base
        else if ch >= 0 then loop ((not escaped) && ch = ascii '\\')
      in
      loop false;
      Some "string"
  | Comment ->
      let rec loop star =
        let ch = next stream in
        if ch = ascii '#' && star then state.tokenizer <- Base
        else if ch >= 0 then loop (ch = ascii '*')
      in
      loop false;
      Some "comment"
  | Unparsed ->
      let rec loop closes =
        let ch = next stream in
        if ch = ascii '#' && closes = 2 then state.tokenizer <- Base
        else if ch = ascii ']' then loop (closes + 1)
        else if ch = ascii ' ' then loop closes
        else if ch >= 0 then loop 0
      in
      loop 0;
      Some "meta"

let token stream state =
  if S.sol stream then state.quote_lookahead <- None;
  if S.eat_space stream then None else scan stream state

let tcl =
  Mode.Parser.create ~name:"tcl"
    ~start_state:(fun _ ->
      {
        tokenizer = Base;
        before_params = false;
        in_params = false;
        quote_lookahead = None;
      })
    ~copy_state:(fun state -> { state with quote_lookahead = None })
    ~language_data:(Mode.data ~line:"#" []) token
