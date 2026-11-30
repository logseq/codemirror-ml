(* Ported from @codemirror/legacy-modes mode/gas.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type context = Base | Block_comment
type state = { mutable context : context }
type architecture = X86 | Arm
type register_style = Variable | Special | Segment | Inherited

let words value = String.split_on_char ' ' value

let dictionary entries =
  let entries = Array.of_list entries in
  Array.sort
    (fun (a, _) (b, _) ->
      let by_length = Int.compare (String.length a) (String.length b) in
      if by_length = 0 then String.compare a b else by_length)
    entries;
  entries

let directives =
  let names =
    words
      ".abort .align .altmacro .ascii .asciz .balign .balignw .balignl \
       .bundle_align_mode .bundle_lock .bundle_unlock .byte .cfi_startproc \
       .comm .data .def .desc .dim .double .eject .else .elseif .end .endef \
       .endfunc .endif .equ .equiv .eqv .err .error .exitm .extern .fail .file \
       .fill .float .func .global .gnu_attribute .hidden .hword .ident .if \
       .incbin .include .int .internal .irp .irpc .lcomm .lflags .line \
       .linkonce .list .ln .loc .loc_mark_labels .local .long .macro .mri \
       .noaltmacro .nolist .octa .offset .org .p2align .popsection .previous \
       .print .protected .psize .purgem .pushsection .quad .reloc .rept .sbttl \
       .scl .section .set .short .single .size .skip .sleb128 .space .stab \
       .string .struct .subsection .symver .tag .text .title .type .uleb128 \
       .val .version .vtable_entry .vtable_inherit .warning .weak .weakref \
       .word"
  in
  (* The ARM table's "syntax" key has no leading dot, so the directive branch
     never finds it when looking up ".syntax". *)
  dictionary (List.map (fun name -> (name, ())) names)

let register_group style names =
  List.map (fun name -> (name, style)) (words names)

let inherited = register_group Inherited "constructor __proto__"

let x86_registers =
  dictionary
    (register_group Variable
       "al ah ax bl bh bx cl ch cx dl dh dx si di sp bp ip"
    @ register_group Special
        "eax rax ebx rbx ecx rcx edx rdx esi rsi edi rdi esp rsp ebp rbp eip \
         rip"
    @ register_group Segment "cs ds ss es fs gs"
    @ inherited)

let arm_registers =
  dictionary
    (register_group Variable "r0 r1 r2 r3 r4 r5 r6 r7 r8 r9 r10 r11 r12"
    @ register_group Special "sp lr pc r13 r14 r15"
    @ inherited)

let ascii_lowercase n = if n >= 0x41 && n <= 0x5a then n + 0x20 else n

let rec compare_word line from length key index =
  if index = length then 0
  else
    let a = ascii_lowercase (Text.get line (from + index)) in
    let b = Char.code key.[index] in
    if a = b then compare_word line from length key (index + 1)
    else Int.compare a b

let lookup entries line from until =
  (* Compare the token's range directly against the immutable ASCII keys. *)
  let length = max 0 (until - from) in
  let rec search low high =
    if low >= high then None
    else
      let mid = low + ((high - low) / 2) in
      let key, value = entries.(mid) in
      let by_length = Int.compare length (String.length key) in
      let ordering =
        if by_length = 0 then compare_word line from length key 0 else by_length
      in
      if ordering < 0 then search low mid
      else if ordering > 0 then search (mid + 1) high
      else Some value
  in
  search 0 (Array.length entries)

let is_digit n = n >= 0x30 && n <= 0x39

let is_word n =
  let lower = ascii_lowercase n in
  is_digit n || n = 0x5f || (lower >= 0x61 && lower <= 0x7a)

let is_hex n =
  let lower = ascii_lowercase n in
  is_digit n || (lower >= 0x61 && lower <= 0x66)

let matches_at text index code =
  index < Text.length text && Text.get text index = code

let scan_while text predicate from =
  let length = Text.length text in
  let rec scan index =
    if index < length && predicate (Text.get text index) then scan (index + 1)
    else index
  in
  scan from

let comment stream state line from =
  let length = Text.length line in
  let rec scan index after_star =
    if index = length then index
    else
      let code = Text.get line index in
      if code = 0x2f && after_star then (
        state.context <- Base;
        index + 1)
      else scan (index + 1) (code = 0x2a)
  in
  Stream.set_pos stream (scan from false);
  Some "comment"

let scan_string stream line from =
  let length = Text.length line in
  let rec scan index escaped =
    if index = length then index
    else
      let code = Text.get line index in
      if code = 0x22 && not escaped then index + 1
      else scan (index + 1) ((not escaped) && code = 0x5c)
  in
  Stream.set_pos stream (scan from false);
  Some "string"

let token architecture line_comment registers stream state =
  let line = Stream.string stream in
  let from = Stream.pos stream in
  match state.context with
  | Block_comment -> comment stream state line from
  | Base ->
      let spaced = scan_while line Stream.is_whitespace_code_unit from in
      if spaced > from then (
        Stream.set_pos stream spaced;
        None)
      else if Stream.eol stream then None
      else
        let code = Text.get line from in
        let after = from + 1 in
        Stream.set_pos stream after;
        if code = 0x2f && matches_at line after 0x2a then (
          state.context <- Block_comment;
          comment stream state line (after + 1))
        else if code = line_comment then (
          Stream.skip_to_end stream;
          Some "comment")
        else if code = 0x22 then scan_string stream line after
        else if code = 0x2e then (
          let stop = scan_while line is_word after in
          Stream.set_pos stream stop;
          match lookup directives line (Stream.start stream) stop with
          | Some () -> Some "builtin"
          | None -> None)
        else if code = 0x3d then (
          Stream.set_pos stream (scan_while line is_word after);
          Some "tag")
        else if code = 0x7b || code = 0x7d then Some "bracket"
        else if is_digit code then (
          let stop =
            if code = 0x30 && matches_at line after 0x78 then
              scan_while line is_hex (after + 1)
            else scan_while line is_digit after
          in
          Stream.set_pos stream stop;
          Some "number")
        else if is_word code then
          let stop = scan_while line is_word after in
          if matches_at line stop 0x3a then (
            Stream.set_pos stream (stop + 1);
            Some "tag")
          else (
            Stream.set_pos stream stop;
            match lookup registers line (Stream.start stream) stop with
            | Some Variable -> Some "variable"
            | Some Special -> Some "variableName.special"
            | Some Segment -> Some "keyword"
            | Some Inherited ->
                (* Upstream's object lookup returns a non-string style here,
                   which its stream language rejects. *)
                invalid_arg "Gas.token: upstream returned a non-string style"
            | None -> None)
        else if architecture = Arm && code = 0x23 then (
          Stream.set_pos stream (scan_while line is_word after);
          Some "number")
        else None

let create architecture line_comment registers =
  let line = String.make 1 line_comment in
  Mode.Parser.create ~name:"gas"
    ~language_data:(Mode.data ~line ~block:("/*", "*/") [])
    ~start_state:(fun _ -> { context = Base })
    ~copy_state:(fun state -> { context = state.context })
    (token architecture (Char.code line_comment) registers)

let gas = create X86 '#' x86_registers
let gas_arm = create Arm '@' arm_registers
