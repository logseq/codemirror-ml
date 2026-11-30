(* Ported from CodeMirror legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Mode
module Regexp = Codemirror_regexp

type context = Start | Instruction | Jump | Operand | Directive
type state = { mutable context : context }

let instruction = regexp ~flags:"i"

let z80_instructions =
  instruction
    {|^(exx?|(ld|cp|in)([di]r?)?|pop|push|ad[cd]|cpl|daa|dec|inc|neg|sbc|sub|and|bit|[cs]cf|x?or|res|set|r[lr]c?a?|r[lr]d|s[lr]a|srl|djnz|nop|rst|[de]i|halt|im|ot[di]r|out[di]?)\b|}

let z80_jumps = instruction {|^(call|j[pr]|ret[in]?|b_?(call|jump))\b|}

let ez80_instructions =
  instruction
    {|^(exx?|(ld|cp)([di]r?)?|[lp]ea|pop|push|ad[cd]|cpl|daa|dec|inc|neg|sbc|sub|and|bit|[cs]cf|x?or|res|set|r[lr]c?a?|r[lr]d|s[lr]a|srl|djnz|nop|[de]i|halt|im|in([di]mr?|ir?|irx|2r?)|ot(dmr?|[id]rx|imr?)|out(0?|[di]r?|[di]2r?)|tst(io)?|slp)(\.([sl]?i)?[sl])?\b|}

let ez80_jumps =
  instruction {|^(((call|j[pr]|rst|ret[in]?)(\.([sl]?i)?[sl])?)|(rs|st)mix)\b|}

let registers = instruction {|^(af?|bc?|c|de?|e|hl?|l|i[xy]?|r|sp)\b|}
let conditions = instruction {|^(n?[zc]|p[oe]?|m)\b|}
let errors = instruction {|^([hl][xy]|i[xy][hl]|slia|sll)\b|}
let digit unit = unit >= 0x30 && unit <= 0x39
let octal unit = unit >= 0x30 && unit <= 0x37
let binary unit = unit = 0x30 || unit = 0x31
let hex unit = digit unit || (unit lor 0x20 >= 0x61 && unit lor 0x20 <= 0x66)

let ascii_word unit =
  digit unit || unit = 0x5f || (unit lor 0x20 >= 0x61 && unit lor 0x20 <= 0x7a)

let rec run line limit predicate pos =
  if pos < limit && predicate (Text.get line pos) then
    run line limit predicate (pos + 1)
  else pos

let eat_while stream predicate =
  let line = Stream.string stream and start = Stream.pos stream in
  let stop = run line (Text.length line) predicate start in
  Stream.set_pos stream stop;
  stop <> start

let number word =
  let stop = run word (Text.length word) ascii_word 0 in
  let nonempty test length = length > 0 && run word length test 0 = length in
  stop > 0
  &&
  match Text.get word (stop - 1) lor 0x20 with
  | 0x68 -> nonempty hex (stop - 1)
  | 0x6f -> nonempty octal (stop - 1)
  | 0x62 -> nonempty binary (stop - 1)
  | 0x64 -> nonempty digit (stop - 1)
  | _ -> nonempty digit stop

let classify_word ~instructions ~jumps stream state =
  (* The upstream unindented numeric check starts after the word. Scanning the
     word has already exhausted any possible initial digit/hex code unit. *)
  if Stream.indentation stream = 0 then None
  else
    let word = Stream.current stream in
    (* All instruction/register matches fit in this prefix, including the
       one-code-unit lookahead for the final ECMAScript word boundary. *)
    let prefix =
      Regexp.Utf16.of_code_units
        (Array.init (min 16 (Text.length word)) (Text.get word))
    in
    let matches re = Option.is_some (fst (Regexp.exec re prefix)) in
    if
      (state.context = Instruction || state.context = Operand)
      && matches registers
    then (
      state.context <- Operand;
      Some "variable")
    else if state.context = Jump && matches conditions then (
      state.context <- Operand;
      Some "variableName.special")
    else if matches instructions then (
      state.context <- Instruction;
      Some "keyword")
    else if matches jumps then (
      state.context <- Jump;
      Some "keyword")
    else if state.context = Operand && number word then Some "number"
    else if matches errors then Some "error"
    else None

let at line pos unit = pos < Text.length line && Text.get line pos = unit

let read_string line start =
  let length = Text.length line in
  let rec scan pos =
    if pos >= length then length
    else
      match Text.get line pos with
      | 0x22 -> pos + 1
      | 0x5c -> scan (pos + 2)
      | _ -> scan (pos + 1)
  in
  scan start

let read_character line start =
  let body pos =
    at line (pos + 1) 0x27
    &&
    match Text.get line pos with
    | 0x0a | 0x0d | 0x2028 | 0x2029 -> false
    | _ -> true
  in
  if at line start 0x5c && body (start + 1) then start + 3
  else if body start then start + 2
  else start

let token ~extended ~instructions ~jumps stream state =
  let col = Stream.column stream in
  if col = 0 then state.context <- Start;
  if Stream.eat_space stream || Stream.eol stream then None
  else if eat_while stream ascii_word then (
    let pos = Stream.pos stream in
    if extended && at (Stream.string stream) pos 0x2e then (
      Stream.set_pos stream (pos + 1);
      ignore (eat_while stream ascii_word));
    classify_word ~instructions ~jumps stream state)
  else
    let line = Stream.string stream and pos = Stream.pos stream in
    let style_if consumed style = if consumed then Some style else None in
    let unit = Text.get line pos in
    Stream.set_pos stream (pos + 1);
    match unit with
    | 0x3b ->
        Stream.skip_to_end stream;
        Some "comment"
    | 0x22 ->
        Stream.set_pos stream (read_string line (pos + 1));
        Some "string"
    | 0x27 ->
        let stop = read_character line (pos + 1) in
        Stream.set_pos stream stop;
        style_if (stop > pos + 1) "number"
    | (0x2e | 0x23) when unit = 0x2e || pos = 0 ->
        state.context <- Directive;
        style_if (eat_while stream ascii_word) "def"
    | 0x24 -> style_if (eat_while stream hex) "number"
    | 0x25 -> style_if (eat_while stream binary) "number"
    | _ -> None

let create ~extended ~instructions ~jumps =
  Parser.create ~name:"z80"
    ~start_state:(fun _ -> { context = Start })
    ~copy_state:(fun state -> { context = state.context })
    (token ~extended ~instructions ~jumps)

let z80 = create ~extended:false ~instructions:z80_instructions ~jumps:z80_jumps

let ez80 =
  create ~extended:true ~instructions:ez80_instructions ~jumps:ez80_jumps
