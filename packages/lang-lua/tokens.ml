(* Adapted from bhsd-harry/codemirror-lang-lua, src/tokens.ts, at
   ff411bbfca09a6524817677235a0dc8db6fb3ce8 (MIT, see LICENSE). *)

module Stream = Lezer_lr.Token.Input_stream
module Terms = Parser_data.Terms

let equals = Char.code '='
let left = Char.code '['
let right = Char.code ']'

let rec skip_equals input offset =
  if Stream.peek input offset = equals then skip_equals input (offset + 1)
  else offset

let opening_level input offset =
  if Stream.peek input offset <> left then None
  else
    let next = skip_equals input (offset + 1) in
    if Stream.peek input next = left then Some (next - offset - 1) else None

let consume_long input ~start level =
  let width = level + 2 in
  (* Probe no farther than the expected closer's width. *)
  let rec closes offset =
    if offset = width - 1 then Stream.peek input offset = right
    else Stream.peek input offset = equals && closes (offset + 1)
  in
  let rec scan code =
    if code < 0 then ()
    else if code = right && closes 1 then
      ignore (Stream.advance ~count:width input : int)
    else scan (Stream.advance input)
  in
  scan (Stream.advance ~count:(start + width) input)

let consume_line input =
  let rec scan code =
    if code >= 0 && code <> Char.code '\n' then scan (Stream.advance input)
  in
  scan (Stream.next input)

let long_tokens : unit Lezer_lr.Stack.t Lezer_lr.Token.t =
  Lezer_lr.Token.external_ (fun input _ ->
      let first = Stream.next input in
      if
        first = Char.code '#' && Stream.pos input = 0
        && Stream.peek input 1 = Char.code '!'
      then (
        consume_line input;
        Stream.accept_token input Terms.t_Comment)
      else if first = Char.code '-' && Stream.peek input 1 = Char.code '-' then (
        (match opening_level input 2 with
        | Some level -> consume_long input ~start:2 level
        | None -> consume_line input);
        Stream.accept_token input Terms.t_Comment)
      else
        match opening_level input 0 with
        | Some level ->
            consume_long input ~start:0 level;
            Stream.accept_token input Terms.t_LongString
        | None -> ())
