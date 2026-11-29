(* Adapted from @codemirror/lang-liquid 6.3.4 src/tokens.ts at
   2afa0e21101505fdf5f433c14c5f757f90115179 (MIT, see LICENSE). *)

module Stream = Lezer_lr.Token.Input_stream
module Terms = Parser_data.Terms

let brace_l = Char.code '{'
let brace_r = Char.code '}'
let percent = Char.code '%'
let dash = Char.code '-'
let hash = Char.code '#'
let space = Char.code ' '
let newline = Char.code '\n'

let letter code =
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122)

let after_inline_comment input scan =
  let rec loop scan =
    let code = Stream.peek input scan in
    if code < 0 || code = newline then scan else loop (scan + 1)
  in
  loop scan

let base =
  Lezer_lr.Token.external_ (fun input _ ->
      let start = Stream.pos input in
      let rec scan_tag scan size =
        let code = Stream.peek input scan in
        if code = space || code = newline then scan_tag (scan + 1) size
        else if code = hash then
          scan_tag (after_inline_comment input (scan + 1)) size
        else if code = dash && size = 2 then
          let scan = scan + 1 in
          scan_tag scan scan
        else
          let is_end =
            code = Char.code 'e'
            && Stream.peek input (scan + 1) = Char.code 'n'
            && Stream.peek input (scan + 2) = Char.code 'd'
          in
          Stream.accept_token ~end_offset:size input
            (if is_end then Terms.t_endTagStart else Terms.t_tagStart)
      in
      let accept_text () =
        if Stream.pos input > start then Stream.accept_token input Terms.t_text
      in
      let rec scan_text () =
        let code = Stream.next input in
        if code < 0 then accept_text ()
        else
          let after = if code = brace_l then Stream.peek input 1 else -1 in
          if after = brace_l || after = percent then
            if Stream.pos input > start then accept_text ()
            else if after = brace_l then
              Stream.accept_token ~end_offset:2 input Terms.t_interpolationStart
            else scan_tag 2 2
          else (
            ignore (Stream.advance input : int);
            if code = newline then accept_text () else scan_text ())
      in
      scan_text ())

let raw_tokenizer end_tag text_term tag_start_term =
  let end_tag_length = String.length end_tag in
  Lezer_lr.Token.external_ (fun input _ ->
      let start = Stream.pos input in
      let rec skip_space scan =
        let code = Stream.peek input scan in
        if code = space || code = newline then skip_space (scan + 1) else scan
      in
      (* Keep the same lookahead as upstream, even when the word differs.
         Lezer uses this information when deciding whether it may reuse a node. *)
      let rec matching_word scan index matches =
        let code = Stream.peek input scan in
        if not (letter code) then matches && index = end_tag_length
        else
          matching_word (scan + 1) (index + 1)
            (matches && index < end_tag_length
            && code = Char.code end_tag.[index])
      in
      let accept_text () =
        if Stream.pos input > start then Stream.accept_token input text_term
      in
      let rec scan_text () =
        let code = Stream.next input in
        if code < 0 then accept_text ()
        else
          let end_size =
            if code = brace_l && Stream.peek input 1 = percent then
              let size = if Stream.peek input 2 = dash then 3 else 2 in
              if matching_word (skip_space size) 0 true then size else 0
            else 0
          in
          if end_size > 0 then
            if Stream.pos input > start then accept_text ()
            else Stream.accept_token ~end_offset:end_size input tag_start_term
          else (
            ignore (Stream.advance input : int);
            if code = newline then accept_text () else scan_text ())
      in
      scan_text ())

let raw = raw_tokenizer "endraw" Terms.t_rawText Terms.t_endrawTagStart
let comment =
  raw_tokenizer "endcomment" Terms.t_commentText Terms.t_endcommentTagStart

let inline_comment =
  Lezer_lr.Token.external_ (fun input _ ->
      if Stream.next input = hash then (
        let rec scan code =
          if
            code < 0 || code = newline
            || ((code = percent || code = brace_r)
               && Stream.peek input 1 = brace_r)
          then Stream.accept_token input Terms.t_InlineComment
          else scan (Stream.advance input)
        in
        scan (Stream.advance input)))
