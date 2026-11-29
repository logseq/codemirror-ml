(* Adapted from @lezer/python 1.1.20, src/tokens.js, at
   411ed29248c897877cec6f81e262057ff869db1d. See LICENSE. *)

open Lezer_lr
open Parser_data.Terms
module Stream = Token.Input_stream
module Text = Lezer_common.Input.Text

let newline = 10
let carriage_return = 13
let space = 32
let tab = 9
let hash_sign = Char.code '#'
let paren_open = Char.code '('
let dot = Char.code '.'
let brace_open = Char.code '{'
let brace_close = Char.code '}'
let single_quote = Char.code '\''
let double_quote = Char.code '"'
let backslash = Char.code '\\'
let cx_bracketed = 1
let cx_string = 2
let cx_double_quote = 4
let cx_long = 8
let cx_raw = 16
let cx_format = 32

type context = {
  parent : context option;
  indent : int;
  flags : int;
  hash : int;
}

let top_indent = { parent = None; indent = 0; flags = 0; hash = 0 }

let push context indent flags =
  (* The upstream hash uses a signed 32-bit shift on the parent hash. *)
  let parent_hash = Int32.(to_int (shift_left (of_int context.hash) 9)) in
  let shifted_indent = Int32.(to_int (shift_left (of_int indent) 4)) in
  let hash = parent_hash + indent + shifted_indent + flags + (flags lsl 6) in
  { parent = Some context; indent; flags; hash }

let pop context = Option.value context.parent ~default:top_indent
let context stack = Option.value (Stack.context stack) ~default:top_indent
let is_line_break ch = ch = newline || ch = carriage_return
let is_space ch = ch = space || ch = tab
let is_blank ch = is_line_break ch || ch = hash_sign
let tab_width depth = 8 - (depth mod 8)
let count_column depth ch = depth + if ch = tab then tab_width depth else 1
let consume input = ignore (Stream.advance input)

let newlines =
  Token.external_ ~contextual:true (fun input stack ->
      let next = Stream.next input in
      if next < 0 then Stream.accept_token input t_eof
      else if (context stack).flags land cx_bracketed <> 0 then (
        if is_line_break next then
          Stream.accept_token ~end_offset:1 input t_newlineBracketed)
      else
        let previous = Stream.peek input (-1) in
        if
          (previous < 0 || is_line_break previous)
          && Stack.can_shift stack t_blankLineStart
        then (
          let spaces = ref 0 in
          while is_space (Stream.next input) do
            consume input;
            incr spaces
          done;
          if is_blank (Stream.next input) then
            Stream.accept_token ~end_offset:(- !spaces) input t_blankLineStart)
        else if is_line_break next then
          Stream.accept_token ~end_offset:1 input t_newline)

let indentation =
  Token.external_ (fun input stack ->
      let context = context stack in
      if context.flags = 0 && is_line_break (Stream.peek input (-1)) then (
        let depth = ref 0 and chars = ref 0 in
        while is_space (Stream.next input) do
          depth := count_column !depth (Stream.next input);
          consume input;
          incr chars
        done;
        if !depth <> context.indent && not (is_blank (Stream.next input)) then
          if !depth < context.indent then
            Stream.accept_token ~end_offset:(- !chars) input t_dedent
          else Stream.accept_token input t_indent))

let term_table ~default entries =
  let max_term =
    List.fold_left (fun max_term (term, _) -> max max_term term) 0 entries
  in
  let table = Array.make (max_term + 1) default in
  List.iter (fun (term, value) -> table.(term) <- value) entries;
  table

let bracketed =
  term_table ~default:false
    (List.map
       (fun term -> (term, true))
       [
         t_ParenthesizedExpression;
         t_TupleExpression;
         t_ComprehensionExpression;
         t_importList;
         t_ArgList;
         t_ParamList;
         t_ArrayExpression;
         t_ArrayComprehensionExpression;
         t_subscript;
         t_SetExpression;
         t_SetComprehensionExpression;
         t_FormatString;
         t_FormatReplacement;
         t_nestedFormatReplacement;
         t_DictionaryExpression;
         t_DictionaryComprehensionExpression;
         t_SequencePattern;
         t_MappingPattern;
         t_PatternArgList;
         t_TypeParamList;
       ])

let string_flags =
  term_table ~default:0
    (List.map
       (fun (term, flags) -> (term, flags lor cx_string))
       [
         (t_stringStart, 0);
         (t_stringStartD, cx_double_quote);
         (t_stringStartL, cx_long);
         (t_stringStartLD, cx_long lor cx_double_quote);
         (t_stringStartR, cx_raw);
         (t_stringStartRD, cx_raw lor cx_double_quote);
         (t_stringStartRL, cx_raw lor cx_long);
         (t_stringStartRLD, cx_raw lor cx_long lor cx_double_quote);
         (t_stringStartF, cx_format);
         (t_stringStartFD, cx_format lor cx_double_quote);
         (t_stringStartFL, cx_format lor cx_long);
         (t_stringStartFLD, cx_format lor cx_long lor cx_double_quote);
         (t_stringStartFR, cx_format lor cx_raw);
         (t_stringStartFRD, cx_format lor cx_raw lor cx_double_quote);
         (t_stringStartFRL, cx_format lor cx_raw lor cx_long);
         ( t_stringStartFRLD,
           cx_format lor cx_raw lor cx_long lor cx_double_quote );
       ])

let count_indent text =
  let depth = ref 0 in
  for i = 0 to Text.length text - 1 do
    depth := count_column !depth (Text.get text i)
  done;
  !depth

let track_indent =
  Stack.tracker ~start:top_indent
    ~reduce:(fun context term _ _ ->
      if
        context.flags land cx_bracketed <> 0
        && term < Array.length bracketed
        && bracketed.(term)
        || (term = t_String || term = t_FormatString)
           && context.flags land cx_string <> 0
      then pop context
      else context)
    ~shift:(fun context term stack input ->
      if term = t_indent then
        let text =
          Stream.read input ~from:(Stream.pos input) ~to_:(Stack.pos stack)
        in
        push context (count_indent text) 0
      else if term = t_dedent then pop context
      else if
        term = t_ParenL || term = t_BracketL || term = t_BraceL
        || term = t_replacementStart
      then push context 0 cx_bracketed
      else if term < Array.length string_flags && string_flags.(term) <> 0 then
        push context 0
          (string_flags.(term) lor (context.flags land cx_bracketed))
      else context)
    ~hash:(fun context -> context.hash)
    ()

let between low high ch = ch >= low && ch <= high

let is_word ch =
  between 48 57 ch || between 65 90 ch || between 97 122 ch || ch = 95

let legacy_print =
  Token.external_ (fun input _ ->
      let rec match_print i =
        if i = 5 then true
        else if Stream.next input <> Char.code "print".[i] then false
        else (
          consume input;
          match_print (i + 1))
      in
      let rec skip_spaces offset =
        let next = Stream.peek input offset in
        if is_space next then skip_spaces (offset + 1)
        else if next <> paren_open && next <> dot && not (is_blank next) then
          Stream.accept_token input t_printKeyword
      in
      if match_print 0 && not (is_word (Stream.next input)) then skip_spaces 0)

let is_hex ch = between 48 57 ch || between 65 70 ch || between 97 102 ch

let rec consume_digits input predicate remaining =
  if remaining > 0 && predicate (Stream.next input) then (
    consume input;
    consume_digits input predicate (remaining - 1))

let is_octal = between 48 55

let skip_escape input ch =
  match Char.chr ch with
  | 'o' -> consume_digits input is_octal 2
  | 'x' -> consume_digits input is_hex 2
  | 'u' -> consume_digits input is_hex 4
  | 'U' -> consume_digits input is_hex 8
  | 'N' when Stream.next input = brace_open ->
      consume input;
      let rec skip_name () =
        let next = Stream.next input in
        if next = brace_close then consume input
        else if
          next >= 0 && next <> single_quote && next <> double_quote
          && next <> newline
        then (
          consume input;
          skip_name ())
      in
      skip_name ()
  | _ -> ()

let strings =
  Token.external_ (fun input stack ->
      let flags = (context stack).flags in
      let quote =
        if flags land cx_double_quote <> 0 then double_quote else single_quote
      in
      let long = flags land cx_long <> 0 in
      let escapes = flags land cx_raw = 0 in
      let format = flags land cx_format <> 0 in
      let start = Stream.pos input in
      let accept term width =
        Stream.accept_token ~end_offset:width input term
      in
      let finish_content () =
        if Stream.pos input > start then
          Stream.accept_token input t_stringContent
      in
      let rec scan () =
        let next = Stream.next input in
        if next < 0 then finish_content ()
        else if format && next = brace_open then
          if Stream.peek input 1 = brace_open then (
            ignore (Stream.advance ~count:2 input);
            scan ())
          else if Stream.pos input = start then accept t_replacementStart 1
          else finish_content ()
        else if escapes && next = backslash then
          if Stream.pos input = start then (
            let escaped = Stream.advance input in
            if escaped >= 0 then (
              consume input;
              if escaped <= 0x7f then skip_escape input escaped);
            Stream.accept_token input t_Escape)
          else finish_content ()
        else if next = backslash && (not escapes) && Stream.peek input 1 >= 0
        then (
          (* Even raw strings skip escaped quotes. *)
          ignore (Stream.advance ~count:2 input);
          scan ())
        else if
          next = quote
          && ((not long)
             || (Stream.peek input 1 = quote && Stream.peek input 2 = quote))
        then
          if Stream.pos input = start then
            accept t_stringEnd (if long then 3 else 1)
          else finish_content ()
        else if next = newline && not long then
          if Stream.pos input = start then Stream.accept_token input t_stringEnd
          else finish_content ()
        else (
          consume input;
          scan ())
      in
      scan ())
