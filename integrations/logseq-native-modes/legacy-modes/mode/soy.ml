(* Adapted from CodeMirror 5.65.18, mode/soy/soy.js.
   Copyright (c) Marijn Haverbeke and others. MIT, see LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Names = Set.Make (String)

type raw_html = Script of Javascript.state | Style of Css.state
type html = { xml : Xml.state; mutable raw : raw_html option }
type local = Html of html | Plain | Js of Javascript.state | Css of Css.state

type prefix =
  | Template_name | Call_name | Namespace_name | Parameter | Argument
  | Variable | Loop | Constant | Export

type header = { name : string; opened : bool }
type group = Parentheses | List of Names.t * bool | Map | Record
type frame =
  | Header of header
  | Prefix of prefix
  | Group of group
  | Group_start of group
  | Parameter_type of char list
  | Quoted of int
  | Comment
  | Literal
  | Import
  | Component

type context = {
  name : string;
  scope : Names.t option;
  embedded : bool;
}

type state = {
  unit_width : int;
  mutable frames : frame list;
  mutable variables : Names.t;
  mutable contexts : context list;
  mutable locals : local list;
  mutable host_limit : (Stream.t * Text.t * int) option;
}

let html =
  (Xml.mk_xml ~html_mode:true ~allow_missing_tag_name:true
     ~multiline_tag_indent_factor:2. ~multiline_tag_indent_past_tag:false ())
    .parser

let js = Javascript.javascript
let css = Css.css

let local unit_width = function
  | "js" -> Js (js.start_state unit_width)
  | "css" -> Css (css.start_state unit_width)
  | "text" | "attributes" | "uri" | "trusted_resource_uri" -> Plain
  | _ -> Html { xml = html.start_state unit_width; raw = None }

let copy_local = function
  | Html state ->
      let raw =
        Option.map
          (function
            | Script state -> Script (js.copy_state state)
            | Style state -> Style (css.copy_state state))
          state.raw
      in
      Html { xml = html.copy_state state.xml; raw }
  | Js state -> Js (js.copy_state state)
  | Css state -> Css (css.copy_state state)
  | Plain -> Plain

let initial_variables = Names.singleton "ij"

let start_state unit_width =
  {
    unit_width;
    frames = [];
    variables = initial_variables;
    contexts = [];
    locals = [ local unit_width "html" ];
    host_limit = None;
  }

let copy_state state =
  { state with locals = List.map copy_local state.locals; host_limit = None }

let push frame state = state.frames <- frame :: state.frames
let pop state = state.frames <- List.tl state.frames
let replace frame state = state.frames <- frame :: List.tl state.frames
let define state name = state.variables <- Names.add name state.variables

let open_context state name scope =
  let scope = if scope then Some state.variables else None in
  state.contexts <- { name; scope; embedded = false } :: state.contexts

let close_context state =
  match state.contexts with
  | [] -> ()
  | context :: rest ->
      Option.iter (fun saved -> state.variables <- saved) context.scope;
      if context.embedded then state.locals <- List.tl state.locals;
      state.contexts <- rest

let set_kind state (header : header) kind =
  match state.contexts with
  | context :: rest when header.opened && context.name = header.name ->
      if context.embedded then state.locals <- List.tl state.locals;
      state.locals <- local state.unit_width kind :: state.locals;
      state.contexts <- { context with embedded = true } :: rest
  | _ -> ()

let prefix = function
  | "template" | "deltemplate" -> Some Template_name
  | "call" | "delcall" -> Some Call_name
  | "namespace" -> Some Namespace_name
  | "@param" | "@param?" | "@inject" | "@inject?" | "@attribute"
  | "@attribute?" | "@state" | "extern" -> Some Parameter
  | "param" -> Some Argument
  | "let" -> Some Variable
  | "for" | "foreach" -> Some Loop
  | "const" -> Some Constant
  | "export" -> Some Export
  | _ -> None

let block = function
  | "template" | "deltemplate" | "element" | "call" | "delcall" | "param"
  | "let" | "for" | "foreach" | "if" | "switch" | "msg" | "select" | "plural"
  | "literal" | "log" | "velog" | "extern" | "export" | "javaimpl" | "jsimpl"
  | "const" -> true
  | _ -> false

let scopes = function
  | "template" | "deltemplate" | "element" | "for" | "foreach" -> true
  | _ -> false

let text_value text = Result.value ~default:"" (Text.to_utf8 text)
let re = Mode.regexp
let matches pattern stream = Option.is_some (Mode.match_regexp pattern stream)

let capture ?consume pattern stream =
  Option.bind (Mode.match_regexp ?consume pattern stream) (fun found -> found.(1))
  |> Option.map text_value

let tag_re = re {|^\{([/@\\]?\w+\??)(?=$|[\s}]|/[/*}])|}
let variable_re = re {|^\$(\w+)|}
let word_re = re {|^(\w+)|}
let call_re = re {|^(\w+)(?=\()|}
let template_re = re {|^(\.?\w+(?:\.\w+)*)|}
let namespace_re = re {|^(\.?[\w.]+)|}
let attribute_re = re {|^([\w?-]+)(?==)|}
let kind_re = re {|^=["']([\w_]+)["']|}
let word_before_colon_re = re {|^\w+(?=\s*:)|}
let word_before_as_re = re {|^\w+(?=\s+as\b)|}
let atom_re = re {|^(?:(?:null|true|false)(?!\w)|0x[\da-fA-F]{2,}|-?(?:\d*\.)?\d+(?:e\d*)?)|}
let operator_re = re {|^(?:\||[+\-*/%]|[=!]=|\?:|[<>]=?)|}
let doc_parameter_re = re {|^@param\??\s+(\w+)|}
let closing_template_re = re {|^\s*\{/(?:template|deltemplate)\b|}
let dedent_re = re {|^\s*\{(?:/|(?:elseif|else|case|default|fallbackmsg|ifempty)\b)|}

let import_word = re {|^import\b|}
let for_word = re {|^for\b|}
let in_word = re {|^in\b|}

let comment_open = Mode.text "/*"
let comment_close = Mode.text "*/"
let literal_open = Mode.text "{literal}"
let literal_close = Mode.text "{/literal}"
let self_close = Mode.text "/}"
let component_open = Mode.text "<{"
let component_end = Mode.text ">"
let component_self_close = Mode.text "/>"
let component_close = Mode.text "</>"
let script_close = Mode.text "</script"
let style_close = Mode.text "</style"

let at text index =
  if index >= 0 && index < Text.length text then Text.get text index else -1

let peek stream = at (Stream.string stream) (Stream.pos stream)
let advance stream = Stream.set_pos stream (Stream.pos stream + 1)
let plain stream = advance stream; None
let is_space = Stream.is_whitespace_code_unit
let ascii_lower unit =
  if unit >= 65 && unit <= 90 then unit + 32 else unit

let raw_end line pos marker =
  let length = Text.length marker in
  let rec matches index =
    if index = length then
      let next = at line (pos + index) in
      next = -1 || next = Char.code '>' || is_space next
    else ascii_lower (at line (pos + index)) = Text.get marker index
         && matches (index + 1)
  in
  matches 0

let raw_marker = function
  | Some (Script _) -> Some script_close
  | Some (Style _) -> Some style_close
  | None -> None

(* Bound the host token before delegating. Backing up the cursor after the
   call would leave HTML (especially quoted attributes) in the wrong state. *)
let limit_token stream stop read =
  let line = Stream.string stream in
  if stop = Text.length line then read ()
  else (
    Stream.set_string stream (Text.sub line 0 stop);
    Fun.protect ~finally:(fun () -> Stream.set_string stream line) read)

let host_boundary state stream literal marker =
  let line = Stream.string stream and start = Stream.pos stream in
  match state.host_limit with
  | Some (cached, source, limit) when stream == cached && line == source && start < limit ->
      limit
  | _ ->
      let length = Text.length line in
      let literal_stop =
        if literal then
          Option.value ~default:length (Text.index_of ~from:start line ~needle:literal_close)
        else length
      in
      let rec scan pos previous_space =
        if pos = literal_stop then literal_stop
        else
          let ch = at line pos and next = at line (pos + 1) in
          let soy_boundary =
            not literal
            && (
              ch = 123 || (ch = 60 && next = 123)
              || (ch = 47 && next = 42)
              || (ch = 47 && next = 47 && previous_space)
              || (ch = 60 && next = 47 && at line (pos + 2) = 62))
          in
          if soy_boundary || Option.exists (raw_end line pos) marker then pos
          else scan (pos + 1) (is_space ch)
      in
      let stop =
        if literal && Option.is_none marker then literal_stop
        else scan start false
      in
      state.host_limit <- Some (stream, line, stop);
      stop

let host state stream ~literal =
  let local = List.hd state.locals in
  let marker =
    match local with Html value -> raw_marker value.raw | _ -> None
  in
  let line = Stream.string stream and start = Stream.pos stream in
  let marker =
    match (local, marker) with
    | Html value, Some close when raw_end line start close ->
        value.raw <- None;
        state.host_limit <- None;
        None
    | _ -> marker
  in
  let stop = host_boundary state stream literal marker in
  let stop = if stop = start then start + 1 else stop in
  limit_token stream stop (fun () ->
      match local with
      | Plain -> Stream.skip_to_end stream; None
      | Js value -> js.token stream value
      | Css value -> css.token stream value
      | Html value -> (
          match value.raw with
          | Some (Script substate) -> js.token stream substate
          | Some (Style substate) -> css.token stream substate
          | None ->
              let pending = Xml.xml_current_tag value.xml in
              let style = html.token stream value.xml in
              if style = Some "angleBracket" && at line start = 62 then
                Option.iter
                  (fun (pending : Xml.current_tag) ->
                    value.raw <-
                      (match String.lowercase_ascii (text_value pending.name) with
                      | "script" -> Some (Script (js.start_state state.unit_width))
                      | "style" -> Some (Style (css.start_state state.unit_width))
                      | _ -> None);
                    if Option.is_some value.raw then state.host_limit <- None)
                  pending;
              style))

let style_reference state name =
  let rec loose = function
    | [] -> false
    | Group (List (_, loose)) :: _ -> loose
    | _ :: rest -> loose rest
  in
  if Names.mem name state.variables then Some "variable-2"
  else if loose state.frames then Some "variable"
  else Some "variableName.special invalid"

let expression stream state =
  match peek stream with
  | 34 | 39 as quote ->
      advance stream;
      push (Quoted quote) state;
      Some "string"
  | 40 -> advance stream; push (Group Parentheses) state; None
  | 91 ->
      advance stream;
      push (Group (List (state.variables, true))) state;
      None
  | _ -> (
      match capture call_re stream with
      | Some "map" -> push (Group_start Map) state; Some "keyword"
      | Some "record" -> push (Group_start Record) state; Some "keyword"
      | Some _ -> Some "variableName.function"
      | None when matches atom_re stream -> Some "atom"
      | None when matches operator_re stream -> Some "operator"
      | None -> (
          match capture variable_re stream with
          | Some name -> style_reference state name
          | None -> (
              match capture word_re stream with
              | Some ("as" | "and" | "or" | "not" | "in" | "if") -> Some "keyword"
              | Some _ -> None
              | None -> plain stream)))

let quoted stream state quote =
  let rec scan () =
    if not (Stream.eol stream) then
      let ch = peek stream in
      advance stream;
      if ch = quote then pop state
      else if ch = 92 then (
        if not (Stream.eol stream) then advance stream)
      else if ch <> 34 && ch <> 39 then scan ()
  in
  scan ();
  Some "string"

let block_comment stream state =
  if Stream.skip_to stream comment_close then (
    ignore (Stream.match_string stream comment_close);
    pop state)
  else Stream.skip_to_end stream;
  if not (List.exists (fun context -> Option.is_some context.scope) state.contexts) then (
    let line = Stream.string stream in
    let last = Stream.pos stream in
    let first = Stream.start stream in
    let fragment = Stream.create ~tab_size:1 ~indent_unit:1 (Text.sub line first (last - first)) in
    let rec parameters () =
      if not (Stream.eol fragment) then (
        (match peek fragment with
        | 64 -> (
            match capture doc_parameter_re fragment with
            | Some name -> define state name
            | None -> advance fragment)
        | _ -> advance fragment);
        parameters ())
    in
    parameters ());
  Some "comment"

let line_comment_here stream =
  let line = Stream.string stream and start = Stream.pos stream in
  let rec after_space pos =
    if is_space (at line pos) then after_space (pos + 1) else pos
  in
  let pos = after_space start in
  (pos > start || Stream.sol stream || is_space (at line (start - 1)))
  && at line pos = 47 && at line (pos + 1) = 47

let is_tag_end stream =
  peek stream = 125 || Stream.match_string ~consume:false stream self_close

let finish_header stream state (header : header) =
  if Stream.match_string stream self_close then (
    if header.opened then close_context state)
  else advance stream;
  pop state;
  if header.name = "/template" || header.name = "/deltemplate" then
    state.variables <- initial_variables;
  Some "keyword"

let start_header state signed_name =
  let closing = signed_name.[0] = '/' in
  let name =
    if closing then String.sub signed_name 1 (String.length signed_name - 1)
    else signed_name
  in
  let opened = not closing && block name in
  let valid =
    if closing then
      match state.contexts with
      | context :: _ when context.name = name || (name = "extern" && context.name = "export") ->
          close_context state;
          true
      | _ -> false
    else (
      if opened then open_context state name (scopes name);
      true)
  in
  push (Header { name = signed_name; opened }) state;
  if not closing then Option.iter (fun leading -> push (Prefix leading) state) (prefix name);
  Some (if valid then "keyword" else "invalid keyword")

let token_prefix stream state leading =
  let finish style =
    pop state;
    style
  in
  let named pattern style =
    match capture pattern stream with
    | Some _ -> finish (Some style)
    | None -> plain stream
  in
  match leading with
  | Template_name -> named template_re "def"
  | Namespace_name -> named namespace_re "variable"
  | Argument -> named word_re "property"
  | Constant -> named word_re "def"
  | Call_name -> (
      match capture template_re stream with
      | Some name -> finish (Some (if name.[0] = '.' then "variable-2" else "variable"))
      | None -> (
          match capture variable_re stream with
          | Some name -> finish (style_reference state name)
          | None -> plain stream))
  | Parameter -> (
      if peek stream = 42 then (
        advance stream;
        replace (Parameter_type []) state;
        Some "type")
      else
        match capture word_re stream with
        | Some name ->
            define state name;
            replace (Parameter_type []) state;
            Some "def"
        | None -> plain stream)
  | Variable -> (
      match capture variable_re stream with
      | Some name -> define state name; finish (Some "def")
      | None -> plain stream)
  | Loop ->
      if matches in_word stream then finish (Some "keyword")
      else (
        match capture variable_re stream with
        | Some name -> define state name; Some "def"
        | None -> plain stream)
  | Export -> (
      match capture word_re stream with
      | Some "const" -> replace (Prefix Constant) state; Some "keyword"
      | Some "extern" -> replace (Prefix Parameter) state; Some "keyword"
      | Some _ -> finish None
      | None -> plain stream)

let token_parameter_type stream state brackets =
  let ch = peek stream in
  match (ch, brackets) with
  | (62, '>' :: rest) | (93, ']' :: rest) | (41, ')' :: rest) ->
      advance stream;
      replace (Parameter_type rest) state;
      None
  | (60 | 91 | 40), _ ->
      advance stream;
      let close = if ch = 60 then '>' else if ch = 91 then ']' else ')' in
      replace (Parameter_type (close :: brackets)) state;
      None
  | 61, [] -> pop state; plain stream
  | 63, _ -> advance stream; Some "type"
  | _, ']' :: _ when matches word_before_colon_re stream -> Some "property"
  | _, _ when matches word_re stream -> Some "type"
  | _, _ -> plain stream

let token_group stream state group =
  let ch = peek stream in
  match group with
  | List (saved, _) when ch = 93 ->
      state.variables <- saved;
      pop state;
      plain stream
  | List (saved, _) when matches for_word stream ->
      replace (Group (List (saved, false))) state;
      push (Prefix Loop) state;
      Some "keyword"
  | (Parentheses | Map | Record) when ch = 41 ->
      pop state;
      plain stream
  | Record when matches word_before_colon_re stream -> Some "property"
  | _ -> expression stream state

let rec token stream state =
  if Stream.eol stream then None
  else
    match state.frames with
    | Quoted quote :: _ -> quoted stream state quote
    | Comment :: _ -> block_comment stream state
    | Literal :: _ ->
        if Stream.match_string ~consume:false stream literal_close then (
          pop state;
          token stream state)
        else host state stream ~literal:true
    | _ when Stream.match_string stream comment_open ->
        push Comment state;
        Some "comment"
    | _ when line_comment_here stream ->
        Stream.skip_to_end stream;
        Some "comment"
    | Group (List (saved, _)) :: _ when is_tag_end stream ->
        state.variables <- saved;
        pop state;
        token stream state
    | (Prefix _ | Parameter_type _ | Group _ | Group_start _) :: _ when is_tag_end stream ->
        pop state;
        token stream state
    | (_ :: _) when Stream.eat_space stream -> None
    | Prefix leading :: _ -> token_prefix stream state leading
    | Group group :: _ -> token_group stream state group
    | Group_start group :: _ -> replace (Group group) state; plain stream
    | Parameter_type brackets :: _ -> token_parameter_type stream state brackets
    | Header header :: _ ->
        if is_tag_end stream then finish_header stream state header
        else (
          match capture attribute_re stream with
          | Some attr ->
              if attr = "kind" then
                Option.iter (set_kind state header) (capture ~consume:false kind_re stream);
              Some "attribute"
          | None -> expression stream state)
    | Component :: _ ->
        if Stream.match_string stream component_self_close
           || Stream.match_string stream component_end
        then (pop state; Some "keyword")
        else if matches attribute_re stream then Some "attribute"
        else expression stream state
    | Import :: _ ->
        if peek stream = 59 then (pop state; plain stream)
        else if matches word_before_as_re stream then Some "variable"
        else (
          match capture word_re stream with
          | Some ("from" | "as") -> Some "keyword"
          | Some _ -> Some "def"
          | None -> expression stream state)
    | [] -> token_top stream state

and token_top stream state =
  let skip_value () =
    match List.hd state.locals with
    | Html value when Option.is_none value.raw -> Xml.skip_attribute value.xml
    | _ -> ()
  in
  if Stream.match_string stream literal_open then (
    open_context state "literal" false;
    push Literal state;
    Some "keyword")
  else if Stream.match_string stream component_open then (
    push Component state;
    push (Header { name = "print"; opened = false }) state;
    Some "keyword")
  else if Stream.match_string stream component_close then Some "keyword"
  else
    match capture tag_re stream with
    | Some name -> skip_value (); start_header state name
    | None when peek stream = 123 ->
        skip_value ();
        advance stream;
        push (Header { name = "print"; opened = false }) state;
        Some "keyword"
    | None when state.contexts = [] && Stream.sol stream && matches import_word stream ->
        push Import state;
        Some "keyword"
    | None -> host state stream ~literal:false

let indent state source ~unit_width =
  match state.frames with
  | Comment :: _ | Quoted _ :: _ -> None
  | _ ->
      if Mode.test closing_template_re source then Some 0
      else
        let depth = List.length state.contexts + (if state.frames = [] then 0 else 1) in
        let depth = if Mode.test dedent_re source then max 0 (depth - 1) else depth in
        let host_indent =
          match List.hd state.locals with
          | Html value -> html.indent value.xml source ~unit_width
          | Js value -> js.indent value source ~unit_width
          | Css value -> css.indent value source ~unit_width
          | Plain -> None
        in
        Some ((depth * unit_width) + Option.value ~default:0 host_indent)

let soy =
  let language_data = Mode.data ~line:"//" ~block:("/*", "*/") ~word_chars:"$" [] in
  Mode.Parser.create ~name:"soy" ~language_data ~start_state ~copy_state ~indent token
