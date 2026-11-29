(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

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

let at line pos = if pos < Text.length line then Text.get line pos else -1
let lower ch = ch >= 0x61 && ch <= 0x7a
let upper ch = ch >= 0x41 && ch <= 0x5a
let digit ch = ch >= 0x30 && ch <= 0x39
let hex ch = digit ch || (ch >= 0x41 && ch <= 0x46) || (ch >= 0x61 && ch <= 0x66)

let rec scan line pos accepts =
  if accepts (at line pos) then scan line (pos + 1) accepts else pos

type lexer = Base | Comment of int | Raw_string | Glsl

type quote_cache = {
  line : Text.t;
  mutable single : int option;
  mutable double : int option;
}

type state = { mutable lexer : lexer; mutable quote_cache : quote_cache option }

let word ch = lower ch || upper ch || digit ch || ch = 0x5f
let spaces = function 0x20 | 0xb | 0xc -> true | _ -> false

let symbol = function
  | 0x2d | 0x26 | 0x2a | 0x2b | 0x2e | 0x5c | 0x2f | 0x3c | 0x3e | 0x3d | 0x3f
  | 0x5e | 0x7c | 0x3a ->
      true
  | _ -> false

let comment line pos state depth =
  let at = at line in
  let rec loop pos depth =
    match at pos with
    | -1 ->
        state.lexer <- Comment depth;
        pos
    | 0x7b when at (pos + 1) = 0x2d -> loop (pos + 2) (depth + 1)
    | 0x2d when at (pos + 1) = 0x7d ->
        if depth = 1 then (
          state.lexer <- Base;
          pos + 2)
        else loop (pos + 2) (depth - 1)
    | _ -> loop (pos + 1) depth
  in
  (loop pos depth, Some "comment")

let raw_string line pos state =
  let at = at line in
  let rec loop pos =
    match at pos with
    | -1 -> pos
    | 0x22 when at (pos + 1) = 0x22 ->
        if at (pos + 2) = 0x22 then (
          state.lexer <- Base;
          pos + 3)
        else loop (pos + 2)
    | _ -> loop (pos + 1)
  in
  (loop pos, Some "string")

let glsl line pos state =
  let at = at line in
  let rec loop pos =
    match at pos with
    | -1 -> pos
    | 0x7c when at (pos + 1) = 0x5d ->
        state.lexer <- Base;
        pos + 2
    | _ -> loop (pos + 1)
  in
  (loop pos, Some "string")

let last_escape state line quote =
  let cache =
    match state.quote_cache with
    | Some cache when cache.line == line -> cache
    | _ ->
        let cache = { line; single = None; double = None } in
        state.quote_cache <- Some cache;
        cache
  in
  match if quote = 0x27 then cache.single else cache.double with
  | Some last -> last
  | None ->
      let rec find pos =
        if pos < 0 || (at line pos = 0x5c && at line (pos + 1) = quote) then pos
        else find (pos - 1)
      in
      let last = find (Text.length line - 2) in
      if quote = 0x27 then cache.single <- Some last
      else cache.double <- Some last;
      last

let quoted state line pos quote =
  (* Upstream skips to every escaped quote first, even past a bare quote. *)
  let last = last_escape state line quote in
  let start = if last >= pos then last + 2 else pos in
  let stop = scan line start (fun ch -> ch <> -1 && ch <> quote) in
  if stop = Text.length line then (stop, Some "error")
  else (stop + 1, Some "string")

let glsl_open = Mode.text "glsl|"

let base stream state line pos =
  let get = at line in
  let ch = get pos and start = pos + 1 in
  let next = get start in
  match ch with
  | -1 -> (pos, Some (if pos = 1 then "def" else "variable"))
  | ch when spaces ch -> (scan line start spaces, None)
  | 0x7b when next = 0x2d -> comment line (start + 1) state 1
  | 0x5b ->
      Stream.set_pos stream start;
      if Stream.match_string stream glsl_open then (
        state.lexer <- Glsl;
        glsl line (Stream.pos stream) state)
      else (start, Some "builtin")
  | 0x28 | 0x29 | 0x2c | 0x5d | 0x7b | 0x7d -> (start, Some "builtin")
  | 0x27 -> quoted state line start 0x27
  | 0x22 when next = 0x22 ->
      if get (start + 1) = 0x22 then (
        state.lexer <- Raw_string;
        raw_string line (start + 2) state)
      else (start + 1, Some "string")
  | 0x22 -> quoted state line start 0x22
  | ch when upper ch -> (scan line start word, Some "type")
  | ch when lower ch ->
      (scan line start word, Some (if start = 1 then "def" else "variable"))
  | 0x30 when next = 0x78 || next = 0x58 ->
      (scan line (start + 1) hex, Some "number")
  | ch when digit ch ->
      let stop = if ch = 0x30 then start else scan line start digit in
      let stop = if get stop = 0x2e then scan line (stop + 1) digit else stop in
      let stop =
        if get stop = 0x65 || get stop = 0x45 then
          let exponent = stop + 1 in
          let exponent =
            if get exponent = 0x2b || get exponent = 0x2d then exponent + 1
            else exponent
          in
          scan line exponent digit
        else stop
      in
      (stop, Some "number")
  | 0x2d when next = 0x2d -> (Text.length line, Some "comment")
  | ch when symbol ch -> (scan line start symbol, Some "keyword")
  | 0x5f -> (start, Some "keyword")
  | _ -> (start, Some "error")

let keywords =
  let words = Words.create 16 in
  List.iter
    (fun word -> Words.add words (Mode.text word) ())
    [
      "case";
      "of";
      "as";
      "if";
      "then";
      "else";
      "let";
      "in";
      "type";
      "alias";
      "module";
      "where";
      "import";
      "exposing";
      "port";
    ];
  words

let token stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  (match state.quote_cache with
  | Some cache when cache.line != line -> state.quote_cache <- None
  | _ -> ());
  let stop, style =
    match state.lexer with
    | Base -> base stream state line pos
    | Comment depth -> comment line pos state depth
    | Raw_string -> raw_string line pos state
    | Glsl -> glsl line pos state
  in
  Stream.set_pos stream stop;
  if Words.mem keywords (Stream.current stream) then Some "keyword" else style

let elm =
  Mode.Parser.create ~name:"elm"
    ~start_state:(fun _ -> { lexer = Base; quote_cache = None })
    ~copy_state:(fun state -> { lexer = state.lexer; quote_cache = None })
    ~language_data:(Mode.data ~line:"--" []) token
