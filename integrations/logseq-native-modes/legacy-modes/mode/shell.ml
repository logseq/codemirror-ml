(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type style = String | Quote | Definition

type frame =
  | Quoted of int * style
  | Open_quote of int
  | Dollar
  | Heredoc of T.t option

type state = { mutable frames : frame list }

let ascii = Char.code
let unit line index = if index < T.length line then T.get line index else -1
let peek stream = unit (S.string stream) (S.pos stream)

let next stream =
  let current = peek stream in
  if current >= 0 then S.set_pos stream (S.pos stream + 1);
  current

let eat stream char =
  if peek stream = ascii char then (
    ignore (next stream);
    true)
  else false

let eat_while stream predicate =
  let line = S.string stream in
  let length = T.length line in
  let rec stop index =
    if index < length && predicate (T.get line index) then stop (index + 1)
    else index
  in
  S.set_pos stream (stop (S.pos stream))

let digit n = n >= ascii '0' && n <= ascii '9'

let word n =
  digit n
  || n = ascii '_'
  || (n >= ascii 'A' && n <= ascii 'Z')
  || (n >= ascii 'a' && n <= ascii 'z')

let atoms = [ "true"; "false" ]

let keywords =
  String.split_on_char ' '
    "if then do else elif while until for in esac fi fin fil done exit set \
     unset export function"

let commands =
  String.split_on_char ' '
    "ab awk bash beep cat cc cd chown chmod chroot clear cp curl cut diff echo \
     find gawk gcc get git grep hg kill killall ln ls make mkdir openssl mv nc \
     nl node npm ping ps restart rm rmdir sed service sh shopt shred source \
     sort sleep ssh start stop su sudo svn tee telnet top touch vi vim wall wc \
     wget who write yes zsh"

module Words = Hashtbl.Make (struct
  type t = T.t

  let equal = T.equal

  let hash text =
    let hash = ref (T.length text) in
    for index = 0 to min 7 (T.length text - 1) do
      hash := !hash * 31 lxor T.get text index
    done;
    !hash
end)

let words =
  let table = Words.create 96 in
  List.iter
    (fun (style, names) ->
      List.iter (fun name -> Words.add table (Mode.text name) style) names)
    [ ("atom", atoms); ("keyword", keywords); ("builtin", commands) ];
  table

let has_word text =
  let rec scan index =
    index < T.length text && (word (T.get text index) || scan (index + 1))
  in
  scan 0

let is_quote n = n = ascii '\'' || n = ascii '"'

let heredoc stream =
  let line = S.string stream in
  ignore (eat stream '-');
  eat_while stream S.is_whitespace_code_unit;
  let start = S.pos stream in
  let current = peek stream in
  if is_quote current then
    let rec close index =
      let current = unit line index in
      if is_quote current then Some index
      else if current < 0 then None
      else close (index + 1)
    in
    match close (start + 1) with
    | Some stop ->
        S.set_pos stream (stop + 1);
        if stop = start + 1 then None
        else Some (T.compact (T.sub line (start + 1) (stop - start - 1)))
    | None -> Some T.empty
  else (
    eat_while stream (fun n -> not (is_quote n || S.is_whitespace_code_unit n));
    Some (T.compact (T.sub line start (S.pos stream - start))))

let styled = function
  | String -> Some "string"
  | Quote -> Some "quote"
  | Definition -> Some "def"

let rec token stream state =
  match state.frames with
  | [] -> base stream state
  | Quoted (opening, style) :: rest -> quoted stream state opening style rest
  | Open_quote opening :: rest ->
      state.frames <- Quoted (opening, String) :: rest;
      ignore (next stream);
      token stream state
  | Dollar :: rest -> (
      if rest <> [] then ignore (eat stream '$');
      match next stream with
      | (39 | 34) as opening ->
          state.frames <- Quoted (opening, String) :: rest;
          token stream state
      | 40 ->
          state.frames <- Quoted (40, Quote) :: rest;
          token stream state
      | 123 ->
          state.frames <- Quoted (123, Definition) :: rest;
          token stream state
      | ch ->
          if not (digit ch) then eat_while stream word;
          state.frames <- rest;
          Some "def")
  | Heredoc delimiter :: rest ->
      if S.sol stream && Option.exists (T.equal (S.string stream)) delimiter
      then state.frames <- rest;
      S.skip_to_end stream;
      Some "string.special"

and quoted stream state opening style rest =
  let closing = match opening with 40 -> 41 | 123 -> 125 | n -> n in
  let rec scan escaped =
    let ch = next stream in
    if ch < 0 then styled style
    else if escaped then scan false
    else if ch = closing then (
      state.frames <- rest;
      styled style)
    else if ch = ascii '$' && opening <> ascii '\'' && peek stream <> closing
    then (
      S.back_up stream 1;
      state.frames <- Dollar :: state.frames;
      styled style)
    else if opening <> closing && ch = opening then (
      state.frames <- Quoted (opening, style) :: state.frames;
      token stream state)
    else if is_quote ch && not (is_quote opening) then (
      state.frames <- Open_quote ch :: state.frames;
      S.back_up stream 1;
      styled style)
    else scan (ch = ascii '\\')
  in
  scan false

and base stream state =
  let remaining () =
    eat_while stream (fun n -> word n || n = ascii '-');
    let current = S.current stream in
    if peek stream = ascii '=' && has_word current then Some "def"
    else Words.find_opt words current
  in
  if S.eat_space stream then None
  else
    let sol = S.sol stream in
    match next stream with
    | 92 ->
        ignore (next stream);
        None
    | (39 | 34 | 96) as opening ->
        state.frames <-
          [ Quoted (opening, if opening = 96 then Quote else String) ];
        token stream state
    | 35 ->
        let shebang = sol && eat stream '!' in
        S.skip_to_end stream;
        Some (if shebang then "meta" else "comment")
    | 36 ->
        state.frames <- [ Dollar ];
        token stream state
    | 43 | 61 -> Some "operator"
    | 45 ->
        ignore (eat stream '-');
        eat_while stream word;
        Some "attribute"
    | 60 ->
        if
          peek stream = ascii '<'
          && unit (S.string stream) (S.pos stream + 1) = ascii '<'
        then (
          S.set_pos stream (S.pos stream + 2);
          Some "operator")
        else if eat stream '<' then (
          state.frames <- [ Heredoc (heredoc stream) ];
          Some "string.special")
        else remaining ()
    | n when digit n ->
        eat_while stream digit;
        if word (peek stream) then remaining () else Some "number"
    | _ -> remaining ()

let shell =
  Mode.Parser.create ~name:"shell"
    ~start_state:(fun _ -> { frames = [] })
    ~copy_state:(fun state -> { frames = state.frames })
    ~language_data:
      (Mode.data ~line:"#"
         ~close_brackets:[ "("; "["; "{"; "'"; "\""; "\096" ]
         ~autocomplete:(atoms @ keywords @ commands)
         [])
    token
