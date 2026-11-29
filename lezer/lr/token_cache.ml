(* Ported from @lezer/lr 1.4.13, parse.ts. See LICENSE. *)
open Constants
open Token

type 'context t = {
  stream : Input_stream.t;
  tables : Tables.t;
  tokenizers : 'context Stack.t Token.t array;
  allows : int -> bool;
  specialize : Input_stream.t -> 'context Stack.t -> Cached.t -> unit;
  tokens : Cached.t array;
  synthetic : Cached.t;
  mutable main : Cached.t;
  mutable actions : int array;
  mutable length : int;
}

(* [empty] is a sentinel and is never written to. *)
let empty = Cached.create ()

let create ~stream ~tables ~tokenizers ~allows ~specialize =
  {
    stream;
    tables;
    tokenizers;
    allows;
    specialize;
    tokens = Array.init (Array.length tokenizers) (fun _ -> Cached.create ());
    synthetic = Cached.create ();
    main = empty;
    actions = Array.make 12 0;
    length = 0;
  }

let reset t = t.main <- empty

let synthetic t pos value end_ =
  let token = t.synthetic in
  token.start <- pos;
  token.value <- value;
  token.end_ <- end_;
  token

let eof_term t = Tables.max_node t.tables + 1

let main_token t stack =
  if t.main != empty then t.main
  else
    let pos = Stack.pos stack and end_ = Input_stream.end_ t.stream in
    synthetic t pos
      (if pos = end_ then eof_term t else err)
      (min (pos + 1) end_)

let token_start t ~default = if t.main == empty then default else t.main.start

let rec contains t action i =
  i < t.length && (t.actions.(i) = action || contains t action (i + 3))

let add (t, term, end_) action wildcard =
  if ((not wildcard) || t.length = 0) && not (contains t action 0) then (
    let i = t.length in
    if i = Array.length t.actions then (
      let grown = Array.make (2 * i) 0 in
      Array.blit t.actions 0 grown 0 i;
      t.actions <- grown);
    t.actions.(i) <- action;
    t.actions.(i + 1) <- term;
    t.actions.(i + 2) <- end_;
    t.length <- i + 3)

let add_actions t state term end_ =
  Tables.add_token_actions t.tables state term (t, term, end_) ~add

let update_token t stack tokenizer token =
  let start = Input_stream.clip_pos t.stream (Stack.pos stack) in
  Input_stream.reset ~token t.stream start;
  Token.run tokenizer ~allows:t.allows t.stream stack;
  if token.Cached.value > -1 then t.specialize t.stream stack token
  else (
    token.value <- err;
    token.end_ <- Input_stream.clip_pos t.stream (start + 1))

let rec scan t stack state mask context pos i lookahead =
  if i >= Array.length t.tokenizers then lookahead
  else
    let tokenizer = t.tokenizers.(i) in
    if
      (1 lsl (i land 31)) land mask = 0
      || (t.main != empty && not (Token.fallback tokenizer))
    then scan t stack state mask context pos (i + 1) lookahead
    else
      let token = t.tokens.(i) in
      if
        Token.contextual tokenizer || token.start <> pos || token.mask <> mask
        || token.context <> context
      then (
        update_token t stack tokenizer token;
        token.mask <- mask;
        token.context <- context);
      let lookahead =
        if token.look_ahead > token.end_ + lookahead_margin then
          max token.look_ahead lookahead
        else lookahead
      in
      if token.value = err then
        scan t stack state mask context pos (i + 1) lookahead
      else
        let start = t.length in
        if token.extended >= 0 then
          add_actions t state token.extended token.end_;
        add_actions t state token.value token.end_;
        if Token.extend tokenizer then
          scan t stack state mask context pos (i + 1) lookahead
        else (
          t.main <- token;
          if t.length > start then lookahead
          else scan t stack state mask context pos (i + 1) lookahead)

let fill t stack =
  let state = Stack.Internal.state stack in
  let mask = Tables.tokenizer_mask t.tables state in
  let context = Stack.Internal.context_hash stack in
  let pos = Stack.pos stack in
  t.length <- 0;
  reset t;
  let lookahead = scan t stack state mask context pos 0 0 in
  if lookahead <> 0 then ignore (Stack.Internal.set_look_ahead stack lookahead);
  if t.main == empty && pos = Input_stream.end_ t.stream then (
    let eof = eof_term t in
    t.main <- synthetic t pos eof pos;
    add_actions t state eof pos)

let actions t = t.actions
let length t = t.length
