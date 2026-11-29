(* Ported from @lezer/html 1.3.13 src/tokens.js at
   36d7e20ef97982ed97e27ab63151326b8ed2ba53. See LICENSE.upstream. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

let self_closer = function
  | "area" | "base" | "br" | "col" | "command" | "embed" | "frame" | "hr"
  | "img" | "input" | "keygen" | "link" | "meta" | "param" | "source" | "track"
  | "wbr" | "menuitem" ->
      true
  | _ -> false

let implicitly_closed = function
  | "dd" | "li" | "optgroup" | "option" | "p" | "rp" | "rt" | "tbody" | "td"
  | "tfoot" | "th" | "tr" | "constructor" | "__proto__" ->
      true
  | _ -> false

let closes_on_open parent name =
  match (parent, name) with
  | ("dd" | "dt"), ("dd" | "dt")
  | "li", "li"
  | "option", ("option" | "optgroup")
  | "optgroup", "optgroup"
  | ( "p",
      ( "address" | "article" | "aside" | "blockquote" | "dir" | "div" | "dl"
      | "fieldset" | "footer" | "form" | "h1" | "h2" | "h3" | "h4" | "h5" | "h6"
      | "header" | "hgroup" | "hr" | "menu" | "nav" | "ol" | "p" | "pre"
      | "section" | "table" | "ul" ) )
  | ("rp" | "rt"), ("rp" | "rt")
  | ("tbody" | "thead"), ("tbody" | "tfoot")
  | ("td" | "th"), ("td" | "th")
  | "tfoot", "tbody"
  | "tr", "tr" ->
      true
  (* The upstream rules are ordinary JS objects, so these spellings can
     resolve to inherited Object or Function properties. *)
  | ( ( "dd" | "dt" | "li" | "option" | "optgroup" | "p" | "rp" | "rt" | "tbody"
      | "td" | "tfoot" | "th" | "thead" | "tr" | "constructor" ),
      ("constructor" | "__proto__") )
  | "__proto__", "constructor"
  | "constructor", ("name" | "length" | "prototype") ->
      true
  | "constructor", ("arguments" | "caller") ->
      invalid_arg "Lezer_html: restricted Function property"
  | _ -> false

let less_than = Char.code '<'
let greater_than = Char.code '>'
let slash = Char.code '/'
let question = Char.code '?'
let bang = Char.code '!'
let dash = Char.code '-'

let name_char ch =
  ch = dash
  || ch = Char.code '.'
  || ch = Char.code ':'
  || (ch >= Char.code 'A' && ch <= Char.code 'Z')
  || ch = Char.code '_'
  || (ch >= Char.code 'a' && ch <= Char.code 'z')
  || ch >= 161

type tag_name = Name of string | Declaration | Missing

let tag_name_after input offset =
  let first = Input.peek input offset in
  if not (name_char first) then
    if first = question || first = bang then Declaration else Missing
  else
    let rec end_of_name index non_ascii =
      let ch = Input.peek input index in
      if not (name_char ch) then (index, non_ascii)
      else end_of_name (index + 1) (non_ascii || ch >= 161)
    in
    let end_, non_ascii = end_of_name (offset + 1) (first >= 161) in
    let length = end_ - offset in
    let code_unit index = Input.peek input (offset + index) in
    let name =
      if not non_ascii then
        String.init length (fun index ->
            Char.lowercase_ascii (Char.chr (code_unit index)))
      else
        match Codemirror_unicode.Utf16.init length code_unit with
        | Ok text ->
            Codemirror_unicode.Case.to_lowercase text
            |> Lezer_common.Input.Text.to_wtf8
        | Error _ -> invalid_arg "Lezer_html: invalid tag name code unit"
    in
    Name name

type element = { name : string; parent : element option; foreign : bool }
type context = element option

let in_foreign = function Some element -> element.foreign | None -> false

let push parent input =
  let name =
    match tag_name_after input 1 with
    | Name name -> name
    | Missing | Declaration -> ""
  in
  Some
    {
      name;
      parent;
      foreign = name = "svg" || name = "math" || in_foreign parent;
    }

let is_start_tag term =
  term = t_StartTag
  || term = t_StartSelfClosingTag
  || term = t_StartScriptTag || term = t_StartStyleTag
  || term = t_StartTextareaTag

let element_context =
  Stack.tracker ~start:None ~strict:false
    ~shift:(fun context term _ input ->
      if is_start_tag term then push context input else context)
    ~reduce:(fun context term _ _ ->
      if term = t_Element then
        Option.bind context (fun element -> element.parent)
      else context)
    ~reuse:(fun context tree _ input ->
      let term = Lezer_common.Node_type.id (Lezer_common.Tree.node_type tree) in
      if term = t_StartTag || term = t_OpenTag then push context input
      else context)
    ()

let stack_context stack = Option.join (Stack.context stack)

let rec has_open_tag name = function
  | None -> false
  | Some element -> element.name = name || has_open_tag name element.parent

let tag_start =
  Token.external_ ~contextual:true (fun input stack ->
      if Input.next input <> less_than then (
        if Input.next input < 0 && Option.is_some (stack_context stack) then
          Input.accept_token input t_missingCloseTag)
      else
        let close = Input.advance input = slash in
        if close then ignore (Input.advance input);
        match tag_name_after input 0 with
        | Declaration -> ()
        | Missing ->
            Input.accept_token input
              (if close then t_IncompleteCloseTag else t_IncompleteTag)
        | Name name -> (
            let context = stack_context stack in
            let parent = Option.map (fun element -> element.name) context in
            if close then (
              if parent = Some name then
                Input.accept_token input t_StartCloseTag
              else if Option.exists implicitly_closed parent then
                Input.accept_token ~end_offset:(-2) input t_missingCloseTag
              else if Stack.dialect_enabled stack t_Dialect_noMatch then
                Input.accept_token input t_NoMatchStartCloseTag
              else if not (has_open_tag name context) then
                Input.accept_token input t_MismatchedStartCloseTag)
            else
              match name with
              | "script" -> Input.accept_token input t_StartScriptTag
              | "style" -> Input.accept_token input t_StartStyleTag
              | "textarea" -> Input.accept_token input t_StartTextareaTag
              | _ when self_closer name ->
                  Input.accept_token input t_StartSelfClosingTag
              | _
                when Option.exists
                       (fun parent -> closes_on_open parent name)
                       parent ->
                  Input.accept_token ~end_offset:(-1) input t_missingCloseTag
              | _ -> Input.accept_token input t_StartTag))

let comment_content =
  Token.external_ (fun input _ ->
      let rec scan dashes i =
        let next = Input.next input in
        if next < 0 then (
          if i <> 0 then Input.accept_token input t_commentContent)
        else if next = greater_than && dashes >= 2 then (
          if i >= 3 then
            Input.accept_token ~end_offset:(-2) input t_commentContent)
        else (
          ignore (Input.advance input);
          scan (if next = dash then dashes + 1 else 0) (i + 1))
      in
      scan 0 0)

let end_tag =
  Token.external_ (fun input stack ->
      let next = Input.next input in
      if next = slash && Input.peek input 1 = greater_than then
        let self_closing =
          Stack.dialect_enabled stack t_Dialect_selfClosing
          || in_foreign (stack_context stack)
        in
        Input.accept_token ~end_offset:2 input
          (if self_closing then t_SelfClosingEndTag else t_EndTag)
      else if next = greater_than then
        Input.accept_token ~end_offset:1 input t_EndTag)

let content_tokenizer tag text_term end_term =
  let last_state = 2 + String.length tag in
  Token.external_ (fun input _ ->
      let rec scan state i =
        let next = Input.next input in
        if next < 0 then (if i <> 0 then Input.accept_token input text_term)
        else if
          (state = 0 && next = less_than)
          || (state = 1 && next = slash)
          || state >= 2 && state < last_state
             && next = Char.code tag.[state - 2]
        then (
          ignore (Input.advance input);
          scan (state + 1) (i + 1))
        else if state = last_state && next = greater_than then
          if i > state then
            Input.accept_token ~end_offset:(-state) input text_term
          else Input.accept_token ~end_offset:(2 - state) input end_term
        else if (next = 10 || next = 13) && i <> 0 then
          Input.accept_token ~end_offset:1 input text_term
        else (
          ignore (Input.advance input);
          scan 0 (i + 1))
      in
      scan 0 0)

let script_tokens =
  content_tokenizer "script" t_scriptText t_StartCloseScriptTag

let style_tokens = content_tokenizer "style" t_styleText t_StartCloseStyleTag

let textarea_tokens =
  content_tokenizer "textarea" t_textareaText t_StartCloseTextareaTag
