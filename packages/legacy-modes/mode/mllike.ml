(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type lexer = Base | String | Raw_string | Comment of int
type state = { mutable lexer : lexer }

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

let common =
  [
    ("as", "keyword");
    ("do", "keyword");
    ("else", "keyword");
    ("end", "keyword");
    ("exception", "keyword");
    ("fun", "keyword");
    ("functor", "keyword");
    ("if", "keyword");
    ("in", "keyword");
    ("include", "keyword");
    ("let", "keyword");
    ("of", "keyword");
    ("open", "keyword");
    ("rec", "keyword");
    ("struct", "keyword");
    ("then", "keyword");
    ("type", "keyword");
    ("val", "keyword");
    ("while", "keyword");
    ("with", "keyword");
  ]

let ocaml_words =
  [
    ("and", "keyword");
    ("assert", "keyword");
    ("begin", "keyword");
    ("class", "keyword");
    ("constraint", "keyword");
    ("done", "keyword");
    ("downto", "keyword");
    ("external", "keyword");
    ("function", "keyword");
    ("initializer", "keyword");
    ("lazy", "keyword");
    ("match", "keyword");
    ("method", "keyword");
    ("module", "keyword");
    ("mutable", "keyword");
    ("new", "keyword");
    ("nonrec", "keyword");
    ("object", "keyword");
    ("private", "keyword");
    ("sig", "keyword");
    ("to", "keyword");
    ("try", "keyword");
    ("value", "keyword");
    ("virtual", "keyword");
    ("when", "keyword");
    ("raise", "builtin");
    ("failwith", "builtin");
    ("true", "builtin");
    ("false", "builtin");
    ("asr", "builtin");
    ("land", "builtin");
    ("lor", "builtin");
    ("lsl", "builtin");
    ("lsr", "builtin");
    ("lxor", "builtin");
    ("mod", "builtin");
    ("or", "builtin");
    ("raise_notrace", "builtin");
    ("trace", "builtin");
    ("exit", "builtin");
    ("print_string", "builtin");
    ("print_endline", "builtin");
    ("int", "type");
    ("float", "type");
    ("bool", "type");
    ("char", "type");
    ("string", "type");
    ("unit", "type");
    ("List", "builtin");
  ]

let fsharp_words =
  [
    ("abstract", "keyword");
    ("assert", "keyword");
    ("base", "keyword");
    ("begin", "keyword");
    ("class", "keyword");
    ("default", "keyword");
    ("delegate", "keyword");
    ("do!", "keyword");
    ("done", "keyword");
    ("downcast", "keyword");
    ("downto", "keyword");
    ("elif", "keyword");
    ("extern", "keyword");
    ("finally", "keyword");
    ("for", "keyword");
    ("function", "keyword");
    ("global", "keyword");
    ("inherit", "keyword");
    ("inline", "keyword");
    ("interface", "keyword");
    ("internal", "keyword");
    ("lazy", "keyword");
    ("let!", "keyword");
    ("match", "keyword");
    ("member", "keyword");
    ("module", "keyword");
    ("mutable", "keyword");
    ("namespace", "keyword");
    ("new", "keyword");
    ("null", "keyword");
    ("override", "keyword");
    ("private", "keyword");
    ("public", "keyword");
    ("return!", "keyword");
    ("return", "keyword");
    ("select", "keyword");
    ("static", "keyword");
    ("to", "keyword");
    ("try", "keyword");
    ("upcast", "keyword");
    ("use!", "keyword");
    ("use", "keyword");
    ("void", "keyword");
    ("when", "keyword");
    ("yield!", "keyword");
    ("yield", "keyword");
    ("atomic", "keyword");
    ("break", "keyword");
    ("checked", "keyword");
    ("component", "keyword");
    ("const", "keyword");
    ("constraint", "keyword");
    ("constructor", "keyword");
    ("continue", "keyword");
    ("eager", "keyword");
    ("event", "keyword");
    ("external", "keyword");
    ("fixed", "keyword");
    ("method", "keyword");
    ("mixin", "keyword");
    ("object", "keyword");
    ("parallel", "keyword");
    ("process", "keyword");
    ("protected", "keyword");
    ("pure", "keyword");
    ("sealed", "keyword");
    ("tailcall", "keyword");
    ("trait", "keyword");
    ("virtual", "keyword");
    ("volatile", "keyword");
    ("List", "builtin");
    ("Seq", "builtin");
    ("Map", "builtin");
    ("Set", "builtin");
    ("Option", "builtin");
    ("int", "builtin");
    ("string", "builtin");
    ("not", "builtin");
    ("true", "builtin");
    ("false", "builtin");
    ("raise", "builtin");
    ("failwith", "builtin");
  ]

let sml_words =
  [
    ("abstype", "keyword");
    ("and", "keyword");
    ("andalso", "keyword");
    ("case", "keyword");
    ("datatype", "keyword");
    ("fn", "keyword");
    ("handle", "keyword");
    ("infix", "keyword");
    ("infixr", "keyword");
    ("local", "keyword");
    ("nonfix", "keyword");
    ("op", "keyword");
    ("orelse", "keyword");
    ("raise", "keyword");
    ("withtype", "keyword");
    ("eqtype", "keyword");
    ("sharing", "keyword");
    ("sig", "keyword");
    ("signature", "keyword");
    ("structure", "keyword");
    ("where", "keyword");
    ("true", "keyword");
    ("false", "keyword");
    ("int", "builtin");
    ("real", "builtin");
    ("string", "builtin");
    ("char", "builtin");
    ("bool", "builtin");
  ]

let at line pos = if pos < Text.length line then Text.get line pos else -1
let within low high ch = ch >= low && ch <= high
let digit = within 0x30 0x39
let hex ch = digit ch || within 0x61 0x66 ch || within 0x41 0x46 ch

let word ch =
  digit ch || within 0x41 0x5a ch || within 0x61 0x7a ch || ch = 0x5f

let identifier ch = word ch || ch >= 0xa1

let rec scan line pos matches =
  if matches (at line pos) then scan line (pos + 1) matches else pos

let token_string stream state =
  let line = Stream.string stream in
  let rec loop pos escaped =
    match at line pos with
    | -1 -> pos
    | 0x22 when not escaped ->
        state.lexer <- Base;
        pos + 1
    | ch -> loop (pos + 1) ((not escaped) && ch = 0x5c)
  in
  Stream.set_pos stream (loop (Stream.pos stream) false);
  Some "string"

let token_raw_string stream state =
  let line = Stream.string stream in
  let rec loop pos previous =
    match at line pos with
    | -1 -> pos
    | 0x7d when previous = 0x7c ->
        state.lexer <- Base;
        pos + 1
    | next -> loop (pos + 1) next
  in
  Stream.set_pos stream (loop (Stream.pos stream) (-1));
  Some "string"

let token_comment stream state depth =
  let line = Stream.string stream in
  let rec loop pos previous depth =
    match at line pos with
    | -1 ->
        state.lexer <- Comment depth;
        pos
    | 0x29 when previous = 0x2a && depth = 1 ->
        state.lexer <- Base;
        pos + 1
    | 0x29 when previous = 0x2a -> loop (pos + 1) 0x29 (depth - 1)
    | 0x2a when previous = 0x28 -> loop (pos + 1) 0x2a (depth + 1)
    | next -> loop (pos + 1) next depth
  in
  Stream.set_pos stream (loop (Stream.pos stream) (-1) depth);
  Some "comment"

let number line pos first =
  let at = at line in
  let stop = pos + 1 in
  let stop =
    if first = 0x30 && (at stop = 0x62 || at stop = 0x42) then
      scan line (stop + 1) (within 0x30 0x31)
    else stop
  in
  let stop =
    if first = 0x30 && (at stop = 0x78 || at stop = 0x58) then
      scan line (stop + 1) hex
    else stop
  in
  if first = 0x30 && (at stop = 0x6f || at stop = 0x4f) then
    scan line (stop + 1) (within 0x30 0x37)
  else
    let stop = scan line stop (fun ch -> digit ch || ch = 0x5f) in
    let stop = if at stop = 0x2e then scan line (stop + 1) digit else stop in
    if at stop = 0x65 || at stop = 0x45 then
      scan line (stop + 1) (fun ch -> digit ch || ch = 0x2b || ch = 0x2d)
    else stop

let base words slash_comments stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  let next = at line (pos + 1) in
  let take stop style =
    Stream.set_pos stream stop;
    Some style
  in
  match at line pos with
  | 0x22 ->
      Stream.set_pos stream (pos + 1);
      state.lexer <- String;
      token_string stream state
  | 0x7b when next = 0x7c ->
      Stream.set_pos stream (pos + 2);
      state.lexer <- Raw_string;
      token_raw_string stream state
  | 0x28 when next = 0x2a && at line (pos + 2) <> 0x29 ->
      Stream.set_pos stream (pos + 2);
      token_comment stream state 1
  | 0x7e | 0x3f -> take (scan line (pos + 1) word) "variableName.special"
  | 0x60 -> take (scan line (pos + 1) word) "quote"
  | 0x2f when slash_comments && next = 0x2f ->
      Stream.skip_to_end stream;
      Some "comment"
  | ch when digit ch -> take (number line pos ch) "number"
  | 0x2b | 0x2d | 0x2a | 0x26 | 0x25 | 0x3d | 0x3c | 0x3e | 0x21 | 0x7c | 0x40
  | 0x2e | 0x3a ->
      take (pos + 1) "operator"
  | ch when ch = -1 || identifier ch ->
      let stop = if ch = -1 then pos else scan line (pos + 1) identifier in
      let style =
        Option.value ~default:"variable"
          (Words.find_opt words
             (Text.sub line (Stream.start stream) (stop - Stream.start stream)))
      in
      take stop style
  | _ ->
      Stream.set_pos stream (pos + 1);
      None

let make ~slash_comments extras =
  let definitions = common @ extras in
  let words = Words.create (List.length definitions) in
  let reversed_hints =
    List.fold_left
      (fun hints (word, style) ->
        let key = Mode.text word in
        let hints = if Words.mem words key then hints else word :: hints in
        Words.replace words key style;
        hints)
      [] definitions
  in
  let language_data =
    Mode.data
      ?line:(if slash_comments then Some "//" else None)
      ~block:("(*", "*)") ~autocomplete:(List.rev reversed_hints) []
  in
  let token stream state =
    if Stream.eat_space stream then None
    else
      match state.lexer with
      | Base -> base words slash_comments stream state
      | String -> token_string stream state
      | Raw_string -> token_raw_string stream state
      | Comment depth -> token_comment stream state depth
  in
  Mode.Parser.create
    ~start_state:(fun _ -> { lexer = Base })
    ~copy_state:(fun state -> { lexer = state.lexer })
    ~language_data token

let o_caml = make ~slash_comments:false ocaml_words
let f_sharp = make ~slash_comments:true fsharp_words
let sml = make ~slash_comments:true sml_words
