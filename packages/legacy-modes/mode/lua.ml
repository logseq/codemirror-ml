(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type long_style = Comment | String
type tokenizer = Normal | Quoted of int | Bracketed of int * long_style
type state = { mutable tokenizer : tokenizer; mutable depth : int }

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

let word_regexp words = Mode.regexp ~flags:"i" ("^(?:" ^ words ^ ")$")

(* The dots in the upstream builtin alternatives are regexp wildcards. *)
let builtins =
  word_regexp
    "_G|_VERSION|assert|collectgarbage|dofile|error|getfenv|getmetatable|ipairs|load|loadfile|loadstring|module|next|pairs|pcall|print|rawequal|rawget|rawset|require|select|setfenv|setmetatable|tonumber|tostring|type|unpack|xpcall|coroutine.create|coroutine.resume|coroutine.running|coroutine.status|coroutine.wrap|coroutine.yield|debug.debug|debug.getfenv|debug.gethook|debug.getinfo|debug.getlocal|debug.getmetatable|debug.getregistry|debug.getupvalue|debug.setfenv|debug.sethook|debug.setlocal|debug.setmetatable|debug.setupvalue|debug.traceback|close|flush|lines|read|seek|setvbuf|write|io.close|io.flush|io.input|io.lines|io.open|io.output|io.popen|io.read|io.stderr|io.stdin|io.stdout|io.tmpfile|io.type|io.write|math.abs|math.acos|math.asin|math.atan|math.atan2|math.ceil|math.cos|math.cosh|math.deg|math.exp|math.floor|math.fmod|math.frexp|math.huge|math.ldexp|math.log|math.log10|math.max|math.min|math.modf|math.pi|math.pow|math.rad|math.random|math.randomseed|math.sin|math.sinh|math.sqrt|math.tan|math.tanh|os.clock|os.date|os.difftime|os.execute|os.exit|os.getenv|os.remove|os.rename|os.setlocale|os.time|os.tmpname|package.cpath|package.loaded|package.loaders|package.loadlib|package.path|package.preload|package.seeall|string.byte|string.char|string.dump|string.find|string.format|string.gmatch|string.gsub|string.len|string.lower|string.match|string.rep|string.reverse|string.sub|string.upper|table.concat|table.insert|table.maxn|table.remove|table.sort"

let keywords =
  word_regexp
    "and|break|elseif|false|nil|not|or|return|true|function|end|if|then|else|do|while|repeat|until|for|in|local"

let indent_words = word_regexp {|function|if|repeat|do|\(|\{|}
let dedent_words = word_regexp {|end|until|\)|\}|}
let dedent_partial = Mode.regexp ~flags:"i" {|^(?:end|until|\)|\}|else|elseif)|}
let indent_on_input = Mode.regexp {|^\s*(?:end|until|else|\)|\})$|}

let bracket_follows stream =
  let ch = peek stream in
  ch = ascii '[' || ch = ascii '='

let bracket_level stream =
  let rec count depth = if eat stream '=' then count (depth + 1) else depth in
  let depth = count 0 in
  ignore (eat stream '[');
  depth

let rec scan stream state =
  match state.tokenizer with
  | Normal -> (
      match next stream with
      | 45 when eat stream '-' ->
          if eat stream '[' && bracket_follows stream then
            begin_long stream state Comment
          else (
            S.skip_to_end stream;
            Some "comment")
      | (34 | 39) as ch ->
          state.tokenizer <- Quoted ch;
          scan stream state
      | 91 when bracket_follows stream -> begin_long stream state String
      | n when digit n ->
          eat_while stream (fun n -> word n || n = ascii '.' || n = ascii '%');
          Some "number"
      | n when word n ->
          eat_while stream (fun n ->
              word n || n = ascii '\\' || n = ascii '-' || n = ascii '.');
          Some "variable"
      | _ -> None)
  | Quoted quote ->
      let rec loop escaped =
        let ch = next stream in
        if ch < 0 then (if not escaped then state.tokenizer <- Normal)
        else if ch = quote && not escaped then state.tokenizer <- Normal
        else loop ((not escaped) && ch = ascii '\\')
      in
      loop false;
      Some "string"
  | Bracketed (level, kind) ->
      let rec loop depth =
        let ch = next stream in
        if ch < 0 then ()
        else if depth < 0 then loop (if ch = ascii ']' then 0 else -1)
        else if ch = ascii '=' then loop (depth + 1)
        else if ch = ascii ']' && depth = level then state.tokenizer <- Normal
        else loop (-1)
      in
      loop (-1);
      Some (match kind with Comment -> "comment" | String -> "string")

and begin_long stream state style =
  state.tokenizer <- Bracketed (bracket_level stream, style);
  scan stream state

let token stream state =
  if S.eat_space stream then None
  else
    let style = scan stream state in
    match style with
    | Some ("comment" | "string" | "number") -> style
    | _ ->
        let word = S.current stream in
        let length = T.length word in
        if length <= 8 then
          if Mode.test indent_words word then state.depth <- state.depth + 1
          else if Mode.test dedent_words word then
            state.depth <- state.depth - 1;
        if style <> Some "variable" then style
        else if length <= 8 && Mode.test keywords word then Some "keyword"
        else if length <= 32 && Mode.test builtins word then Some "builtin"
        else style

let lua =
  Mode.Parser.create ~name:"lua"
    ~start_state:(fun _ -> { tokenizer = Normal; depth = 0 })
    ~copy_state:(fun state ->
      { tokenizer = state.tokenizer; depth = state.depth })
    ~indent:(fun state after ~unit_width ->
      Some
        (unit_width
        * (state.depth - if Mode.test dedent_partial after then 1 else 0)))
    ~language_data:
      (Mode.data ~line:"--" ~block:("--[[", "]]--")
         ~indent_on_input:(Mode.test indent_on_input)
         [])
    token
