(* Ported from @codemirror/legacy-modes mode/vhdl.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type delimiter = Round | Square | Curly
type alignment = Pending | Aligned | Unaligned

type context =
  | Top of int
  | Statement of { indented : int; parent : context }
  | Delimited of {
      delimiter : delimiter;
      indented : int;
      column : int;
      alignment : alignment;
      parent : context;
    }

type state = { mutable context : context; mutable indented : int }

type token_kind =
  | Meta
  | Comment
  | String
  | Special_string
  | Number
  | Operator
  | Keyword
  | Block_keyword
  | Variable
  | Open of delimiter
  | Close of delimiter
  | Terminator
  | Other_punctuation

let is_ascii_upper code = code >= 0x41 && code <= 0x5a
let is_ascii_lower code = code >= 0x61 && code <= 0x7a
let is_digit code = code >= 0x30 && code <= 0x39

let ascii_lower code =
  if is_ascii_upper code then code + 0x20
  else if code = 0x212a then 0x6b
  else code

let keyword_buckets, keyword_stride =
  let words =
    String.split_on_char ','
      ("abs,access,after,alias,all,and,architecture,array,assert,attribute,begin,block,"
     ^ "body,buffer,bus,case,component,configuration,constant,disconnect,downto,else,elsif,end,end \
        block,end case,"
     ^ "end component,end for,end generate,end if,end loop,end process,end \
        record,end units,entity,exit,file,for,"
     ^ "function,generate,generic,generic \
        map,group,guarded,if,impure,in,inertial,inout,is,label,library,linkage,"
     ^ "literal,loop,map,mod,nand,new,next,nor,null,of,on,open,or,others,out,package,package \
        body,port,port map,"
     ^ "postponed,procedure,process,pure,range,record,register,reject,rem,report,return,rol,ror,select,severity,signal,"
     ^ "sla,sll,sra,srl,subtype,then,to,transport,type,unaffected,units,until,use,variable,wait,when,while,with,xnor,xor"
      )
  in
  let block_words =
    String.split_on_char ','
      "architecture,entity,begin,case,port,else,elsif,end,for,function,if"
  in
  let stride =
    1
    + List.fold_left
        (fun longest word -> max longest (String.length word))
        0 words
  in
  let buckets = Array.make (26 * stride) [] in
  List.iter
    (fun word ->
      let first_letter = Char.code word.[0] - 0x61 in
      let index = (first_letter * stride) + String.length word in
      buckets.(index) <- (word, List.mem word block_words) :: buckets.(index))
    words;
  (buckets, stride)

let rec matches_word text start word index =
  index = String.length word
  || ascii_lower (Text.get text (start + index)) = Char.code word.[index]
     && matches_word text start word (index + 1)

let rec has_uniform_case text index stop upper =
  index = stop
  || is_ascii_upper (Text.get text index) = upper
     && has_uniform_case text (index + 1) stop upper

let is_block_spelling text start stop =
  (* Upstream only treats lowercase, uppercase, and initial-capital
     spellings as block keywords, even though all mixed cases get styled. *)
  let upper =
    is_ascii_upper (Text.get text start)
    && is_ascii_upper (Text.get text (start + 1))
  in
  has_uniform_case text (start + 1) stop upper

let rec find_keyword text start stop = function
  | [] -> Variable
  | (word, block) :: rest ->
      if matches_word text start word 0 then
        if block && is_block_spelling text start stop then Block_keyword
        else Keyword
      else find_keyword text start stop rest

let classify_word text start stop =
  let width = stop - start in
  if width <= 0 || width >= keyword_stride then Variable
  else
    let first = ascii_lower (Text.get text start) in
    if not (is_ascii_lower first) then Variable
    else
      let bucket = ((first - 0x61) * keyword_stride) + width in
      (* The upstream atom [null] is shadowed by the keyword of the same name. *)
      find_keyword text start stop keyword_buckets.(bucket)

let classify_current stream text length stop =
  let start = Stream.start stream in
  let start = if start < 0 then max 0 (length + start) else start in
  classify_word text start stop

let is_word code =
  is_ascii_lower code || is_ascii_upper code || is_digit code || code = 0x5f

let is_identifier code = is_word code || code = 0x24
let is_number_continue code = is_word code || code = 0x2e || code = 0x27

let is_operator =
  let ascii = Array.make 128 false in
  String.iter
    (fun char -> ascii.(Char.code char) <- true)
    "&|~><!)(*#%@+/=?:;}{,.^-[]";
  fun code -> code < Array.length ascii && ascii.(code)

let rec skip_while text length test index =
  if index < length && test (Text.get text index) then
    skip_while text length test (index + 1)
  else index

let rec skip_quoted text length quote index =
  (* The source compares a single code unit with the two-character "--"
     escape, so a quote always closes and strings always reset at EOL. *)
  if index = length then index
  else if Text.get text index = quote then index + 1
  else skip_quoted text length quote (index + 1)

let consume stream text length from code =
  let next = from + 1 in
  match code with
  | 0x60 | 0x24 ->
      Stream.set_pos stream (skip_while text length is_identifier next);
      Meta
  | 0x22 | 0x27 ->
      Stream.set_pos stream (skip_quoted text length code next);
      if code = 0x22 then Special_string else String
  | 0x2d when next < length && Text.get text next = 0x2d ->
      Stream.skip_to_end stream;
      Comment
  | 0x28 ->
      Stream.set_pos stream next;
      Open Round
  | 0x29 ->
      Stream.set_pos stream next;
      Close Round
  | 0x5b ->
      Stream.set_pos stream next;
      Open Square
  | 0x5d ->
      Stream.set_pos stream next;
      Close Square
  | 0x7b ->
      Stream.set_pos stream next;
      Open Curly
  | 0x7d ->
      Stream.set_pos stream next;
      Close Curly
  | 0x3b | 0x3a ->
      Stream.set_pos stream next;
      Terminator
  | 0x2c | 0x2e ->
      Stream.set_pos stream next;
      Other_punctuation
  | code when is_digit code ->
      Stream.set_pos stream (skip_while text length is_number_continue next);
      Number
  | code when is_operator code ->
      Stream.set_pos stream (skip_while text length is_operator next);
      Operator
  | _ ->
      let stop = skip_while text length is_identifier next in
      Stream.set_pos stream stop;
      classify_current stream text length stop

let set_alignment state alignment =
  match state.context with
  | Delimited ({ alignment = Pending; _ } as context) ->
      state.context <- Delimited { context with alignment }
  | _ -> ()

let rec drop_statements = function
  | Statement { parent; _ } -> drop_statements parent
  | context -> context

let update_context stream state kind =
  set_alignment state Aligned;
  match (kind, state.context) with
  | Terminator, Statement { parent; _ } -> state.context <- parent
  | Open delimiter, parent ->
      state.context <-
        Delimited
          {
            delimiter;
            indented = state.indented;
            column = Stream.column stream;
            alignment = Pending;
            parent;
          }
  | Close Curly, context -> (
      match drop_statements context with
      | Delimited { delimiter = Curly; indented; parent; _ } ->
          state.indented <- indented;
          state.context <- drop_statements parent
      | context -> state.context <- context)
  | Close closing, Delimited { delimiter; indented; parent; _ }
    when closing = delimiter ->
      state.indented <- indented;
      state.context <- parent
  | _, ((Top _ | Delimited { delimiter = Curly; _ }) as parent)
  | Block_keyword, (Statement _ as parent) ->
      state.context <- Statement { indented = state.indented; parent }
  | _ -> ()

let meta_style = Some "meta"
let comment_style = Some "comment"
let string_style = Some "string"
let special_string_style = Some "string.special"
let number_style = Some "number"
let operator_style = Some "operator"
let keyword_style = Some "keyword"
let variable_style = Some "variable"

let style = function
  | Meta -> meta_style
  | Comment -> comment_style
  | String -> string_style
  | Special_string -> special_string_style
  | Number -> number_style
  | Operator -> operator_style
  | Keyword | Block_keyword -> keyword_style
  | Variable -> variable_style
  | Open _ | Close _ | Terminator | Other_punctuation -> None

let token stream state =
  if Stream.sol stream then (
    set_alignment state Unaligned;
    state.indented <- Stream.indentation stream);
  let text = Stream.string stream in
  let length = Text.length text in
  let pos = Stream.pos stream in
  let code = if pos >= length then -1 else Text.get text pos in
  if Stream.is_whitespace_code_unit code then (
    Stream.set_pos stream
      (skip_while text length Stream.is_whitespace_code_unit (pos + 1));
    None)
  else
    let kind =
      if pos >= length then classify_current stream text length length
      else consume stream text length pos code
    in
    match kind with
    | Meta | Comment -> style kind
    | _ ->
        update_context stream state kind;
        style kind

let closing_code = function Round -> 0x29 | Square -> 0x5d | Curly -> 0x7d

let indent state after ~unit_width =
  let first = if Text.length after = 0 then -1 else Text.get after 0 in
  let width =
    match state.context with
    | Top indented -> indented + unit_width
    | Statement { indented; _ } ->
        indented + if first = 0x7b then 0 else unit_width
    | Delimited { delimiter; indented; column; alignment; _ } ->
        let closing = first = closing_code delimiter in
        if alignment = Aligned then column + if closing then 0 else 1
        else indented + if closing then 0 else unit_width
  in
  Some width

let indent_on_input text =
  let last = Text.length text - 1 in
  last >= 0
  && (let code = Text.get text last in
      code = 0x7b || code = 0x7d)
  && skip_while text last Stream.is_whitespace_code_unit 0 = last

let vhdl =
  Mode.Parser.create ~name:"vhdl"
    ~start_state:(fun indent_unit ->
      { context = Top (-indent_unit); indented = 0 })
    ~copy_state:(fun state ->
      { context = state.context; indented = state.indented })
    ~indent
    ~language_data:(Mode.data ~line:"--" ~indent_on_input [])
    token
