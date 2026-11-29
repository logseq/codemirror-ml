(* Ported from CodeMirror Legacy Modes 6.5.5, mode/pegjs.js, at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module Text = Mode.Text

type lexical = Grammar | String of int | Block_comment

type state = {
  mutable lexical : lexical;
  mutable character_class : bool;
  mutable brace_depth : int;
  mutable local_state : Javascript.state option;
}

let javascript = Javascript.javascript

let start_state _ =
  {
    lexical = Grammar;
    character_class = false;
    brace_depth = 0;
    local_state = None;
  }

(* The upstream stream language's default copy only clones the outer record. *)
let copy_state state = { state with lexical = state.lexical }
let char c = Char.code c

let code line index =
  if index >= 0 && index < Text.length line then Text.get line index else -1

let identifier_start n =
  (n >= char 'a' && n <= char 'z')
  || (n >= char 'A' && n <= char 'Z')
  || n = char '_'

let identifier_unit n = identifier_start n || (n >= char '0' && n <= char '9')

let rec identifier_end line i =
  if identifier_unit (code line i) then identifier_end line (i + 1) else i

let string_token stream state quote =
  let text = S.string stream in
  let rec read i =
    let n = code text i in
    if n = -1 then i
    else if n = quote then (
      state.lexical <- Grammar;
      i + 1)
    else if n = char '\\' then read (min (i + 2) (Text.length text))
    else read (i + 1)
  in
  S.set_pos stream (read (S.pos stream));
  Some "property string"

let comment_token stream state =
  let text = S.string stream in
  let rec read i =
    let n = code text i in
    if n = -1 then i
    else if n = char '*' && code text (i + 1) = char '/' then (
      state.lexical <- Grammar;
      i + 2)
    else read (i + 1)
  in
  S.set_pos stream (read (S.pos stream));
  Some "comment"

let line_terminator = function
  | 0x000a | 0x000d | 0x2028 | 0x2029 -> true
  | _ -> false

let character_class_token stream state =
  let text = S.string stream in
  let rec read i =
    let n = code text i in
    if n = -1 then i
    else if n = char ']' then (
      state.character_class <- false;
      i)
    else if n = char '\\' then
      let escaped = code text (i + 1) in
      if escaped = -1 || line_terminator escaped then (
        state.character_class <- false;
        i)
      else read (i + 2)
    else read (i + 1)
  in
  S.set_pos stream (read (S.pos stream));
  None

let embedded_token stream state =
  let local =
    match state.local_state with
    | Some local -> local
    | None ->
        (* Upstream invokes startState without an indentation unit, and
           PEG delegates tokenization only. *)
        let local = javascript.start_state 0 in
        state.local_state <- Some local;
        local
  in
  let style = javascript.token stream local in
  (if Option.is_none style then
     let text = S.string stream in
     for i = S.start stream to S.pos stream - 1 do
       match code text i with
       | 123 -> state.brace_depth <- state.brace_depth + 1
       | 125 -> state.brace_depth <- state.brace_depth - 1
       | _ -> ()
     done);
  style

let token stream state =
  let text = S.string stream in
  let at = S.pos stream in
  let n = code text at in
  match state.lexical with
  | String quote -> string_token stream state quote
  | Block_comment -> comment_token stream state
  | Grammar ->
      if n = char '"' || n = char '\'' then (
        state.lexical <- String n;
        S.set_pos stream (at + 1);
        string_token stream state n)
      else if n = char '/' && code text (at + 1) = char '*' then (
        state.lexical <- Block_comment;
        S.set_pos stream (at + 2);
        comment_token stream state)
      else if state.character_class then character_class_token stream state
      else if n = char '[' then (
        S.set_pos stream (at + 1);
        state.character_class <- true;
        Some "bracket")
      else if n = char '/' && code text (at + 1) = char '/' then (
        S.skip_to_end stream;
        Some "comment")
      else if state.brace_depth <> 0 || n = char '{' then
        embedded_token stream state
      else if identifier_start n then (
        let stop = identifier_end text (at + 1) in
        S.set_pos stream stop;
        if code text stop = char ':' then Some "variable" else Some "variable-2")
      else if n = char ']' || n = char '(' || n = char ')' then (
        S.set_pos stream (at + 1);
        Some "bracket")
      else (
        if (not (S.eat_space stream)) && n <> -1 then S.set_pos stream (at + 1);
        None)

let pegjs = Mode.Parser.create ~name:"pegjs" ~start_state ~copy_state token
