(* Region scanning is adapted from @codemirror/lang-jinja 6.0.1, src/tokens.ts,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c. Vocabulary is adapted from
   CodeMirror 5.65.18, mode/django/django.js and mode/tornado/tornado.js.
   Copyright (c) Marijn Haverbeke and others. See LICENSE. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

let is_space = function
  | 9 | 10 | 11 | 12 | 13 | 32 | 0x00a0 | 0x1680 | 0x2028 | 0x2029 | 0x202f
  | 0x205f | 0x3000 | 0xfeff -> true
  | ch -> ch >= 0x2000 && ch <= 0x200a

let rec skip_space input offset =
  if is_space (Input.peek input offset) then skip_space input (offset + 1)
  else offset

let starts_with input offset word =
  let rec loop i =
    i = String.length word
    || (Input.peek input (offset + i) = Char.code word.[i] && loop (i + 1))
  in
  loop 0

let scan_region delimiter text_token input _ =
  let start = Input.pos input in
  let rec scan () =
    let ch = Input.next input in
    if ch >= 0 then
      match delimiter input with
      | Some (term, size) ->
          if Input.pos input = start then
            Input.accept_token ~end_offset:size input term
      | None ->
          ignore (Input.advance input);
          if ch <> 10 then scan ()
  in
  scan ();
  if Input.pos input > start then Input.accept_token input text_token

let django_comment_start input =
  let first = skip_space input 2 in
  let after = first + String.length "comment" in
  if
    starts_with input first "comment"
    && (is_space (Input.peek input after) || starts_with input after "%}")
  then Some (t_blockStart, after)
  else Some (t_DirectiveStart, 2)

let base ~django =
  let opening input =
    if Input.next input <> Char.code '{' then None
    (* Tornado treats a template opening followed by ! as literal text. *)
    else if not django && Input.peek input 2 = Char.code '!' then None
    else
      match Input.peek input 1 with
      | 123 -> Some (t_InterpolationStart, 2)
      | 35 -> Some (t_inlineStart, 2)
      | 37 ->
          if django then django_comment_start input else Some (t_DirectiveStart, 2)
      | _ -> None
  in
  Token.external_ (scan_region opening t_Text)

let django_base = base ~django:true
let tornado_base = base ~django:false

let inline_comment =
  let closing input =
    if starts_with input 0 "#}" then Some (t_inlineEnd, 2) else None
  in
  Token.external_ (scan_region closing t_inlineText)

let block_comment =
  let closing input =
    if not (starts_with input 0 "{%") then None
    else
      let first = skip_space input 2 in
      if not (starts_with input first "endcomment") then None
      else
        let after = skip_space input (first + String.length "endcomment") in
        if starts_with input after "%}" then Some (t_blockEnd, after + 2)
        else None
  in
  Token.external_ (scan_region closing t_blockText)

let django_word text stack =
  match Lezer_common.Input.Text.to_wtf8 text with
  | ("in" | "is" | "not" | "or" | "and") when Stack.can_shift stack t_WordOperator ->
      t_WordOperator
  | ("block" | "endblock" | "for" | "endfor" | "true" | "false" | "filter"
  | "endfilter" | "loop" | "none" | "self" | "super" | "if" | "elif" | "endif"
  | "as" | "else" | "import" | "with" | "endwith" | "without" | "context"
  | "ifequal" | "endifequal" | "ifnotequal" | "endifnotequal" | "extends"
  | "include" | "load" | "comment" | "endcomment" | "empty" | "url" | "static"
  | "trans" | "blocktrans" | "endblocktrans" | "now" | "regroup" | "lorem"
  | "ifchanged" | "endifchanged" | "firstof" | "debug" | "cycle" | "csrf_token"
  | "autoescape" | "endautoescape" | "spaceless" | "endspaceless" | "ssi"
  | "templatetag" | "verbatim" | "endverbatim" | "widthratio" | "translate"
  | "blocktranslate" | "endblocktranslate") when Stack.can_shift stack t_Keyword ->
      t_Keyword
  | _ -> -1

let tornado_word text _ =
  match Lezer_common.Input.Text.to_wtf8 text with
  | "and" | "in" | "is" | "not" | "or" -> t_WordOperator
  | "as" | "assert" | "autoescape" | "block" | "break" | "class" | "comment"
  | "context" | "continue" | "datetime" | "def" | "del" | "elif" | "else" | "end"
  | "escape" | "except" | "exec" | "extends" | "false" | "finally" | "for" | "from"
  | "global" | "if" | "import" | "include" | "json_encode" | "lambda" | "length"
  | "linkify" | "load" | "module" | "none" | "pass" | "print" | "put" | "raise"
  | "raw" | "return" | "self" | "set" | "squeeze" | "super" | "true" | "try"
  | "url_escape" | "while" | "with" | "without" | "xhtml_escape" | "yield"
  | "apply" | "whitespace" | "True" | "False" | "None" ->
      t_Keyword
  | _ -> -1
