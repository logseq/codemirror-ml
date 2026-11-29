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

let keywords =
  [
    "case";
    "class";
    "data";
    "default";
    "deriving";
    "do";
    "else";
    "foreign";
    "if";
    "import";
    "in";
    "infix";
    "infixl";
    "infixr";
    "instance";
    "let";
    "module";
    "newtype";
    "of";
    "then";
    "type";
    "where";
    "_";
    "..";
    ":";
    "::";
    "=";
    "\\";
    "<-";
    "->";
    "@";
    "~";
    "=>";
  ]

let builtins =
  [
    "!!";
    "$!";
    "$";
    "&&";
    "+";
    "++";
    "-";
    ".";
    "/";
    "/=";
    "<";
    "<*";
    "<=";
    "<$>";
    "<*>";
    "=<<";
    "==";
    ">";
    ">=";
    ">>";
    ">>=";
    "^";
    "^^";
    "||";
    "*";
    "*>";
    "**";
    "Applicative";
    "Bool";
    "Bounded";
    "Char";
    "Double";
    "EQ";
    "Either";
    "Enum";
    "Eq";
    "False";
    "FilePath";
    "Float";
    "Floating";
    "Fractional";
    "Functor";
    "GT";
    "IO";
    "IOError";
    "Int";
    "Integer";
    "Integral";
    "Just";
    "LT";
    "Left";
    "Maybe";
    "Monad";
    "Nothing";
    "Num";
    "Ord";
    "Ordering";
    "Rational";
    "Read";
    "ReadS";
    "Real";
    "RealFloat";
    "RealFrac";
    "Right";
    "Show";
    "ShowS";
    "String";
    "True";
    "abs";
    "acos";
    "acosh";
    "all";
    "and";
    "any";
    "appendFile";
    "asTypeOf";
    "asin";
    "asinh";
    "atan";
    "atan2";
    "atanh";
    "break";
    "catch";
    "ceiling";
    "compare";
    "concat";
    "concatMap";
    "const";
    "cos";
    "cosh";
    "curry";
    "cycle";
    "decodeFloat";
    "div";
    "divMod";
    "drop";
    "dropWhile";
    "either";
    "elem";
    "encodeFloat";
    "enumFrom";
    "enumFromThen";
    "enumFromThenTo";
    "enumFromTo";
    "error";
    "even";
    "exp";
    "exponent";
    "fail";
    "filter";
    "flip";
    "floatDigits";
    "floatRadix";
    "floatRange";
    "floor";
    "fmap";
    "foldl";
    "foldl1";
    "foldr";
    "foldr1";
    "fromEnum";
    "fromInteger";
    "fromIntegral";
    "fromRational";
    "fst";
    "gcd";
    "getChar";
    "getContents";
    "getLine";
    "head";
    "id";
    "init";
    "interact";
    "ioError";
    "isDenormalized";
    "isIEEE";
    "isInfinite";
    "isNaN";
    "isNegativeZero";
    "iterate";
    "last";
    "lcm";
    "length";
    "lex";
    "lines";
    "log";
    "logBase";
    "lookup";
    "map";
    "mapM";
    "mapM_";
    "max";
    "maxBound";
    "maximum";
    "maybe";
    "min";
    "minBound";
    "minimum";
    "mod";
    "negate";
    "not";
    "notElem";
    "null";
    "odd";
    "or";
    "otherwise";
    "pi";
    "pred";
    "print";
    "product";
    "properFraction";
    "pure";
    "putChar";
    "putStr";
    "putStrLn";
    "quot";
    "quotRem";
    "read";
    "readFile";
    "readIO";
    "readList";
    "readLn";
    "readParen";
    "reads";
    "readsPrec";
    "realToFrac";
    "recip";
    "rem";
    "repeat";
    "replicate";
    "return";
    "reverse";
    "round";
    "scaleFloat";
    "scanl";
    "scanl1";
    "scanr";
    "scanr1";
    "seq";
    "sequence";
    "sequence_";
    "show";
    "showChar";
    "showList";
    "showParen";
    "showString";
    "shows";
    "showsPrec";
    "significand";
    "signum";
    "sin";
    "sinh";
    "snd";
    "span";
    "splitAt";
    "sqrt";
    "subtract";
    "succ";
    "sum";
    "tail";
    "take";
    "takeWhile";
    "tan";
    "tanh";
    "toEnum";
    "toInteger";
    "toRational";
    "truncate";
    "uncurry";
    "undefined";
    "unlines";
    "until";
    "unwords";
    "unzip";
    "unzip3";
    "userError";
    "words";
    "writeFile";
    "zip";
    "zip3";
    "zipWith";
    "zipWith3";
  ]

let at line pos = if pos < Text.length line then Text.get line pos else -1
let lower ch = ch >= 0x61 && ch <= 0x7a
let upper ch = ch >= 0x41 && ch <= 0x5a
let digit ch = ch >= 0x30 && ch <= 0x39
let hex ch = digit ch || (ch >= 0x41 && ch <= 0x46) || (ch >= 0x61 && ch <= 0x66)

let rec scan line pos accepts =
  if accepts (at line pos) then scan line (pos + 1) accepts else pos

type comment_style = Comment | Pragma
type lexer = Base | Nested_comment of comment_style * int | String_gap
type state = { mutable lexer : lexer }

let white = function 0x20 | 0x9 | 0xb | 0xc -> true | _ -> false

let ident ch =
  lower ch || upper ch || digit ch || ch = 0x5f || ch = 0x27 || ch >= 0xa1

let symbol = function
  | 0x2d | 0x21 | 0x23 | 0x24 | 0x25 | 0x26 | 0x2a | 0x2b | 0x2e | 0x2f | 0x3c
  | 0x3d | 0x3e | 0x3f | 0x40 | 0x5c | 0x5e | 0x7c | 0x7e | 0x3a ->
      true
  | _ -> false

let comment line pos state style depth =
  let at = at line in
  let rec loop pos depth =
    match at pos with
    | -1 ->
        state.lexer <- Nested_comment (style, depth);
        pos
    | 0x7b when at (pos + 1) = 0x2d -> loop (pos + 2) (depth + 1)
    | 0x2d when at (pos + 1) = 0x7d ->
        if depth = 1 then (
          state.lexer <- Base;
          pos + 2)
        else loop (pos + 2) (depth - 1)
    | _ -> loop (pos + 1) depth
  in
  ( loop pos depth,
    Some (match style with Comment -> "comment" | Pragma -> "meta") )

let string_literal line pos state =
  let at = at line in
  let rec loop pos =
    match at pos with
    | -1 ->
        state.lexer <- Base;
        (pos, Some "error")
    | 0x22 ->
        state.lexer <- Base;
        (pos + 1, Some "string")
    | 0x5c -> (
        match at (pos + 1) with
        | -1 ->
            state.lexer <- String_gap;
            (pos + 1, Some "string")
        | ch when white ch ->
            state.lexer <- String_gap;
            (pos + 2, Some "string")
        | _ -> loop (pos + 2))
    | _ -> loop (pos + 1)
  in
  loop pos

let base line pos state =
  let get = at line in
  let ch = get pos and start = pos + 1 in
  let next = get start in
  match ch with
  | -1 -> (pos, Some "variable")
  | ch when white ch -> (scan line start white, None)
  | 0x7b when next = 0x2d ->
      if get (start + 1) = 0x23 then comment line (start + 2) state Pragma 1
      else comment line (start + 1) state Comment 1
  | 0x28 | 0x29 | 0x2c | 0x3b | 0x5b | 0x5d | 0x60 | 0x7b | 0x7d -> (start, None)
  | 0x27 ->
      let character = if next = 0x5c then start + 1 else start in
      let stop = min (Text.length line) (character + 1) in
      if get stop = 0x27 then (stop + 1, Some "string") else (stop, Some "error")
  | 0x22 -> string_literal line start state
  | ch when upper ch ->
      let stop = scan line start ident in
      if get stop = 0x2e then (stop + 1, Some "qualifier")
      else (stop, Some "type")
  | ch when lower ch || ch = 0x5f -> (scan line start ident, Some "variable")
  | 0x30 when next = 0x78 || next = 0x58 ->
      (scan line (start + 1) hex, Some "integer")
  | 0x30 when next = 0x6f || next = 0x4f ->
      (scan line (start + 1) (fun ch -> ch >= 0x30 && ch <= 0x37), Some "number")
  | ch when digit ch ->
      let stop = scan line start digit in
      let stop =
        if get stop = 0x2e && digit (get (stop + 1)) then
          scan line (stop + 1) digit
        else stop
      in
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
  | 0x2e when next = 0x2e -> (start + 1, Some "keyword")
  | 0x2d when next = 0x2d ->
      let stop = scan line (start + 1) (( = ) 0x2d) in
      if symbol (get stop) then (scan line (stop + 1) symbol, Some "variable")
      else (Text.length line, Some "comment")
  | ch when symbol ch -> (scan line start symbol, Some "variable")
  | _ -> (start, Some "error")

let words =
  let words = Words.create (List.length keywords + List.length builtins) in
  List.iter
    (fun word -> Words.replace words (Mode.text word) "keyword")
    keywords;
  List.iter
    (fun word -> Words.replace words (Mode.text word) "builtin")
    builtins;
  words

let token stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  let stop, style =
    match state.lexer with
    | Base -> base line pos state
    | Nested_comment (style, depth) -> comment line pos state style depth
    | String_gap ->
        if at line pos = 0x5c then string_literal line (pos + 1) state
        else (
          state.lexer <- Base;
          (min (Text.length line) (pos + 1), Some "error"))
  in
  Stream.set_pos stream stop;
  match Words.find_opt words (Stream.current stream) with
  | Some _ as known -> known
  | None -> style

let haskell =
  Mode.Parser.create ~name:"haskell"
    ~start_state:(fun _ -> { lexer = Base })
    ~copy_state:(fun state -> { lexer = state.lexer })
    ~language_data:(Mode.data ~line:"--" ~block:("{-", "-}") [])
    token
