(* Ported from @codemirror/legacy-modes mode/livescript.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Stream.Text
module Regexp = Codemirror_regexp

type phase =
  | Start
  | Heregex
  | Key
  | Comment
  | Single_doc
  | Double_doc
  | Single_string
  | Double_string
  | Backtick
  | Words

type heregex_miss = { line : Text.t; from : int; through : int }

type state = {
  mutable phase : phase;
  mutable last_indent : int;
  mutable last_text : Text.t;
  mutable heregex_miss : heregex_miss option;
  mutable regexp_line : (Text.t * Regexp.Utf16.t) option;
}

type rule = { pattern : Regexp.t; style : string option; next : phase option }

let identifier =
  {|(?![\d\s])[$\w\xAA-\uFFDC](?:(?!\s)[$\w\xAA-\uFFDC]|-[A-Za-z])*|}

let keyword_end = {|(?![$\w]|-[A-Za-z]|\s*:(?![:=]))|}

let indenter =
  Mode.regexp
    ({|(?:[({[=:]|[-~]>|\b(?:e(?:lse|xport)|d(?:o|efault)|t(?:ry|hen)|finally|import(?:\s*all)?|const|var|let|new|catch(?:\s*|}
   ^ identifier ^ {|)?))\s*$|})

let rule ?next style pattern =
  (* Sticky matching retains the upstream prefix constraint and prevents the
     engine from searching later positions after a failed rule. *)
  { pattern = Mode.regexp ~flags:"y" pattern; style = Some style; next }

let start_rules =
  [
    rule ~next:Comment "docComment" {|/\*|};
    rule "comment" {|#.*|};
    rule "keyword"
      ({|(?:t(?:h(?:is|row|en)|ry|ypeof!?)|c(?:on(?:tinue|st)|a(?:se|tch)|lass)|i(?:n(?:stanceof)?|mp(?:ort(?:\s+all)?|lements)|[fs])|d(?:e(?:fault|lete|bugger)|o)|f(?:or(?:\s+own)?|inally|unction)|s(?:uper|witch)|e(?:lse|x(?:tends|port)|val)|a(?:nd|rguments)|n(?:ew|ot)|un(?:less|til)|w(?:hile|ith)|o[fr]|return|break|let|var|loop)|}
     ^ keyword_end);
    rule "atom"
      ("(?:true|false|yes|no|on|off|null|void|undefined)" ^ keyword_end);
    rule "invalid"
      ("(?:p(?:ackage|r(?:ivate|otected)|ublic)|i(?:mplements|nterface)|enum|static|yield)"
     ^ keyword_end);
    rule "className standard"
      ("(?:R(?:e(?:gExp|ferenceError)|angeError)|S(?:tring|yntaxError)|E(?:rror|valError)|Array|Boolean|Date|Function|Number|Object|TypeError|URIError)"
     ^ keyword_end);
    rule "variableName function standard"
      ("(?:is(?:NaN|Finite)|parse(?:Int|Float)|Math|JSON|(?:en|de)codeURI(?:Component)?)"
     ^ keyword_end);
    rule "variableName standard"
      ("(?:t(?:hat|il|o)|f(?:rom|allthrough)|it|by|e)" ^ keyword_end);
    rule "variableName" (identifier ^ {|\s*:(?![:=])|});
    rule "variableName" identifier;
    rule "operatorKeyword" {|(?:\.{3}|\s+\?)|};
    rule ~next:Key "keyword" {|(?:@+|::|\.\.)|};
    rule ~next:Key "operatorKeyword" {|\.\s*|};
    rule "string" {|\\\S[^\s,;)}\]]*|};
    rule ~next:Single_doc "docString" "'''";
    rule ~next:Double_doc "docString" {|"""|};
    rule ~next:Single_string "string" "'";
    rule ~next:Double_string "string" {|"|};
    rule ~next:Backtick "string" "`";
    rule ~next:Words "string" {|<\[|};
    rule ~next:Heregex "regexp" "//";
    rule ~next:Key "regexp"
      {|\/(?:[^[\/\n\\]*(?:(?:\\.|\[[^\]\n\\]*(?:\\.[^\]\n\\]*)*\])[^[\/\n\\]*)*)\/[gimy$]{0,4}|};
    rule "number"
      {|(?:0x[\da-fA-F][\da-fA-F_]*|(?:[2-9]|[12]\d|3[0-6])r[\da-zA-Z][\da-zA-Z_]*|(?:\d[\d_]*(?:\.\d[\d_]*)?|\.\d[\d_]*)(?:e[+-]?\d[\d_]*)?[\w$]*)|};
    rule "paren" {|[({[]|};
    rule ~next:Key "paren" {|[)}\]]|};
    rule "operatorKeyword" {|\S+|};
    rule "content" {|\s+|};
  ]

let heregex_rules =
  [
    rule "regexp" {|\s*#{|};
    rule "comment" {|\s+(?:#.*)?|};
    rule "regexp" {|\S+|};
  ]

let key_rules =
  [
    rule "operatorKeyword" {|[.?@!]+|};
    rule ~next:Start "variableName" identifier;
  ]

let comment_rules =
  [ rule ~next:Start "docComment" {|.*?\*/|}; rule "docComment" ".+" ]

let string_fill = rule "string" ".+"
let string_rules ending = [ rule ~next:Key "string" ending; string_fill ]
let single_doc_rules = string_rules {|.*?'''|}
let double_doc_rules = string_rules {|.*?"""|}
let single_string_rules = string_rules {|[^\\']*(?:\\.[^\\']*)*'|}
let double_string_rules = string_rules {|[^\\"]*(?:\\.[^\\"]*)*"|}
let backtick_rules = string_rules {|[^\\`]*(?:\\.[^\\`]*)*`|}
let words_rules = string_rules {|.*?\]>|}

let rules = function
  | Start -> start_rules
  | Heregex -> heregex_rules
  | Key -> key_rules
  | Comment -> comment_rules
  | Single_doc -> single_doc_rules
  | Double_doc -> double_doc_rules
  | Single_string -> single_string_rules
  | Double_string -> double_string_rules
  | Backtick -> backtick_rules
  | Words -> words_rules

let regexp_input stream state =
  let line = Stream.string stream in
  match state.regexp_line with
  | Some (previous, input) when previous == line -> input
  | _ ->
      let input = Regexp.Utf16.of_code_units (Text.to_code_units line) in
      state.regexp_line <- Some (line, input);
      input

let rec match_token stream state input = function
  | rule :: rest -> (
      match Regexp.exec ~last_index:(Stream.pos stream) rule.pattern input with
      | None, _ -> match_token stream state input rest
      | Some _, stop ->
          Stream.set_pos stream stop;
          Option.iter (fun phase -> state.phase <- phase) rule.next;
          rule.style)
  | [] when state.phase = Key ->
      (* The upstream key fallback changes state with a zero-width match. *)
      state.phase <- Start;
      match_token stream state input start_rules
  | [] ->
      ignore (Stream.next stream);
      Some "error"

let ecmascript_line_break = function
  | 0x0a | 0x0d | 0x2028 | 0x2029 -> true
  | _ -> false

let heregex_flag = function
  | 0x67 | 0x69 | 0x6d | 0x79 | 0x24 | 0x3f -> true (* gimy$? *)
  | _ -> false

let close_heregex stream state =
  let line = Stream.string stream in
  let from = Stream.pos stream in
  let limit = Text.length line in
  let slash = Char.code '/' in
  (* Implements .*?//[gimy$?]{0,4}. A failed search stays valid for subsequent
     cursors through the same non-line-breaking segment. *)
  let rec scan offset =
    if offset >= limit || ecmascript_line_break (Text.get line offset) then (
      state.heregex_miss <- Some { line; from; through = offset };
      false)
    else if
      Text.get line offset = slash
      && offset + 1 < limit
      && Text.get line (offset + 1) = slash
    then (
      let rec flags offset remaining =
        if
          remaining > 0 && offset < limit && heregex_flag (Text.get line offset)
        then flags (offset + 1) (remaining - 1)
        else offset
      in
      Stream.set_pos stream (flags (offset + 2) 4);
      state.heregex_miss <- None;
      state.phase <- Start;
      true)
    else scan (offset + 1)
  in
  match state.heregex_miss with
  | Some miss
    when line == miss.line && from >= miss.from && from <= miss.through ->
      false
  | _ -> scan from

let token stream state =
  (match state.regexp_line with
  | Some (previous, _) when previous != Stream.string stream ->
      state.regexp_line <- None
  | _ -> ());
  let style =
    if state.phase = Heregex && close_heregex stream state then Some "regexp"
    else
      match_token stream state (regexp_input stream state) (rules state.phase)
  in
  state.last_indent <- Stream.indentation stream;
  state.last_text <- Stream.current stream;
  style

let start_state _ =
  {
    phase = Start;
    last_indent = 0;
    last_text = Text.empty;
    heregex_miss = None;
    regexp_line = None;
  }

let copy_state state =
  {
    state with
    last_text = Text.compact state.last_text;
    heregex_miss = None;
    regexp_line = None;
  }

let indent state _ ~unit_width:_ =
  let extra = if Mode.test indenter state.last_text then 2 else 0 in
  Some (state.last_indent + extra)

let live_script =
  Mode.Parser.create ~name:"livescript" ~start_state ~copy_state ~indent token
