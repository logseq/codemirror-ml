(* Ported from @codemirror/legacy-modes 6.5.5, mode/verilog.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

let code_unit text index =
  if index < 0 || index >= Text.length text then -1 else Text.get text index

let ascii_at text index =
  let unit = code_unit text index in
  if unit >= 0 && unit < 128 then Char.chr unit else '\x00'

let rec scan predicate text pos =
  if predicate (ascii_at text pos) then scan predicate text (pos + 1) else pos

let rec scan_space text pos =
  if Stream.is_whitespace_code_unit (code_unit text pos) then
    scan_space text (pos + 1)
  else pos

let equal_ascii text start stop literal =
  let rec loop index =
    index = String.length literal
    || code_unit text (start + index) = Char.code literal.[index]
       && loop (index + 1)
  in
  stop - start = String.length literal && loop 0

let digit = function '0' .. '9' -> true | _ -> false
let digit_or_separator ch = ch = '_' || digit ch

let word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let identifier ch = ch = '$' || word ch
let delay_char ch = ch = '.' || digit_or_separator ch
let space ch = ch = ' '
let tab ch = ch = '\t'
let bracket = function '(' | ')' | '{' | '}' | '[' | ']' -> true | _ -> false

let operator = function
  | '+' | '-' | '*' | '/' | '!' | '~' | '&' | '|' | '^' | '%' | '=' | '?' | ':'
    ->
      true
  | _ -> false

let def = Some "def"
let meta = Some "meta"
let comment = Some "comment"
let number = Some "number"
let string_style = Some "string"
let keyword_style = Some "keyword"
let variable = Some "variable"
let bracket_style = Some "bracket"

type kind = Top | Statement | Bracket of char | Block of string | Fork
type alignment = Undecided | Unaligned | Aligned

type context = {
  kind : kind;
  indented_at_open : int;
  column : int;
  alignment : alignment;
  previous : context option;
}

type lexer = Base | String | Block_comment

type tlv_context = {
  mutable active : bool;
  mutable next_indent : int;
  mutable in_comment : bool;
  mutable scopes : int;
}

type state = {
  mutable lexer : lexer;
  mutable context : context;
  mutable indented : int;
  tlv_state : tlv_context option;
}

type verilog_state = state
type tlv_state = state
type opening = No_opening | Starts_statement | Starts_block of kind
type action = Inert | No_action | Mark of char | Word of string * opening

let block_pairs =
  List.map
    (fun word -> (word, Block ("end" ^ word)))
    (String.split_on_char ' '
       "case checker class clocking config function generate interface module \
        package primitive program property specify sequence table task")
  @ [
      ("begin", Block "end");
      ("casex", Block "endcase");
      ("casez", Block "endcase");
      ("do", Block "while");
      ("fork", Fork);
      ("covergroup", Block "endgroup");
    ]

let fork_closers = [ "join"; "join_any"; "join_none" ]

(* Use bounded, read-only keyword buckets keyed by the ASCII spelling without
   constructing a string or UTF-16 slice for each identifier. *)
let hash_char hash code = ((hash * 31) + code) land 255

let keyword_table, max_keyword_length =
  let keywords =
    "accept_on alias always always_comb always_ff always_latch and assert \
     assign assume automatic before begin bind bins binsof bit break buf \
     bufif0 bufif1 byte case casex casez cell chandle checker class clocking \
     cmos config const constraint context continue cover covergroup coverpoint \
     cross deassign default defparam design disable dist do edge else end \
     endcase endchecker endclass endclocking endconfig endfunction endgenerate \
     endgroup endinterface endmodule endpackage endprimitive endprogram \
     endproperty endspecify endsequence endtable endtask enum event eventually \
     expect export extends extern final first_match for force foreach forever \
     fork forkjoin function generate genvar global highz0 highz1 if iff ifnone \
     ignore_bins illegal_bins implements implies import incdir include initial \
     inout input inside instance int integer interconnect interface intersect \
     join join_any join_none large let liblist library local localparam logic \
     longint macromodule matches medium modport module nand negedge nettype \
     new nexttime nmos nor noshowcancelled not notif0 notif1 null or output \
     package packed parameter pmos posedge primitive priority program property \
     protected pull0 pull1 pulldown pullup pulsestyle_ondetect \
     pulsestyle_onevent pure rand randc randcase randsequence rcmos real \
     realtime ref reg reject_on release repeat restrict return rnmos rpmos \
     rtran rtranif0 rtranif1 s_always s_eventually s_nexttime s_until \
     s_until_with scalared sequence shortint shortreal showcancelled signed \
     small soft solve specify specparam static string strong strong0 strong1 \
     struct super supply0 supply1 sync_accept_on sync_reject_on table tagged \
     task this throughout time timeprecision timeunit tran tranif0 tranif1 tri \
     tri0 tri1 triand trior trireg type typedef union unique unique0 unsigned \
     until until_with untyped use uwire var vectored virtual void wait \
     wait_order wand weak weak0 weak1 while wildcard wire with within wor xnor \
     xor" |> String.split_on_char ' '
  in
  let statements =
    String.split_on_char ' '
      "always always_comb always_ff always_latch assert assign assume else \
       export for foreach forever if import initial repeat while"
  in
  (* The source looks up identifiers in ordinary JavaScript object literals.
     Inherited Object.prototype names therefore also start statements. *)
  let inherited =
    String.split_on_char ' '
      "__defineGetter__ __defineSetter__ __lookupGetter__ __lookupSetter__ \
       __proto__ constructor hasOwnProperty isPrototypeOf propertyIsEnumerable \
       toLocaleString toString valueOf"
  in
  let table = Array.make 256 [] in
  let longest =
    List.fold_left
      (fun longest name ->
        let opening =
          if List.mem name statements || List.mem name inherited then
            Starts_statement
          else
            match List.assoc_opt name block_pairs with
            | Some kind -> Starts_block kind
            | None -> No_opening
        in
        let index =
          String.fold_left (fun hash ch -> hash_char hash (Char.code ch)) 0 name
        in
        table.(index) <-
          (name, (keyword_style, Word (name, opening))) :: table.(index);
        max longest (String.length name))
      0 (keywords @ inherited)
  in
  (table, longest)

let variable_token = (variable, Inert)

let classify_identifier text start stop =
  if stop - start > max_keyword_length then variable_token
  else
    let rec hash pos accum =
      if pos = stop then accum
      else hash (pos + 1) (hash_char accum (code_unit text pos))
    in
    let rec lookup = function
      | [] -> variable_token
      | (name, result) :: rest ->
          if equal_ascii text start stop name then result else lookup rest
    in
    lookup keyword_table.(hash start 0)

let numeric_digit base ch =
  match (base, Char.lowercase_ascii ch) with
  | 'd', '0' .. '9'
  | 'b', ('0' | '1' | 'x' | 'z')
  | 'o', ('0' .. '7' | 'x' | 'z')
  | 'h', ('0' .. '9' | 'a' .. 'f' | 'x' | 'z' | '?') ->
      true
  | _ -> false

let rec scan_based base text pos =
  let ch = ascii_at text pos in
  if ch = '_' || numeric_digit base ch then scan_based base text (pos + 1)
  else pos

let based_number_end text digits_end =
  let apostrophe = scan_space text digits_end in
  if ascii_at text apostrophe <> '\'' then -1
  else
    let base_pos =
      match ascii_at text (apostrophe + 1) with
      | 's' | 'S' -> apostrophe + 2
      | _ -> apostrophe + 1
    in
    match Char.lowercase_ascii (ascii_at text base_pos) with
    | ('d' | 'b' | 'o' | 'h') as base ->
        let first = scan_space text (base_pos + 1) in
        if numeric_digit base (ascii_at text first) then
          scan_based base text (first + 1)
        else -1
    | _ -> -1

let number_end text pos =
  let first = ascii_at text pos in
  if first = '\'' then based_number_end text pos
  else if not (digit first) then -1
  else
    let digits = scan digit text (pos + 1) in
    let unsigned = scan digit_or_separator text digits in
    let real =
      if ascii_at text unsigned = '.' && digit (ascii_at text (unsigned + 1))
      then scan digit_or_separator text (unsigned + 2)
      else unsigned
    in
    match ascii_at text real with
    | 'e' | 'E' ->
        let exponent =
          if ascii_at text (real + 1) = '-' then real + 2 else real + 1
        in
        let stop = scan digit_or_separator text exponent in
        if stop > exponent then stop else real
    | _ when real > unsigned -> real
    | _ -> max unsigned (based_number_end text digits)

let line_break = function 0xa | 0xd | 0x2028 | 0x2029 -> true | _ -> false

let rec comment_end ~single_line text pos =
  let unit = code_unit text pos in
  if unit < 0 || (single_line && line_break unit) then -1
  else if unit = Char.code '*' && ascii_at text (pos + 1) = '/' then pos + 2
  else comment_end ~single_line text (pos + 1)

let string_token stream state text pos =
  let rec find escaped pos =
    match code_unit text pos with
    | -1 ->
        if not escaped then state.lexer <- Base;
        pos
    | 0x22 when not escaped ->
        state.lexer <- Base;
        pos + 1
    | unit -> find ((not escaped) && unit = 0x5c) (pos + 1)
  in
  Stream.set_pos stream (find false pos);
  (string_style, No_action)

let comment_token stream state text pos =
  let stop = comment_end ~single_line:false text pos in
  if stop < 0 then Stream.skip_to_end stream
  else (
    Stream.set_pos stream stop;
    state.lexer <- Base);
  (comment, Inert)

let empty_token = (None, No_action)
let def_token = (def, No_action)
let meta_token = (meta, Inert)
let number_token = (number, No_action)
let comment_style_token = (comment, Inert)

let punctuation_token = function
  | ';' -> (None, Mark ';')
  | ':' -> (None, Mark ':')
  | '(' -> (bracket_style, Mark '(')
  | ')' -> (bracket_style, Mark ')')
  | '[' -> (bracket_style, Mark '[')
  | ']' -> (bracket_style, Mark ']')
  | '{' -> (bracket_style, Mark '{')
  | '}' -> (bracket_style, Mark '}')
  | _ -> empty_token

let base_token stream state text pos =
  let finish stop token =
    Stream.set_pos stream stop;
    token
  in
  match ascii_at text pos with
  | (',' | '.' | ';' | ':' | '(' | ')' | '[' | ']' | '{' | '}') as ch ->
      finish (pos + 1) (punctuation_token ch)
  | ('\x60' | '$') as ch ->
      let stop = scan identifier text (pos + 1) in
      let token =
        if stop = pos + 1 then empty_token
        else if ch = '$' then meta_token
        else def_token
      in
      finish stop token
  | '#' -> finish (scan delay_char text (pos + 1)) def_token
  | '"' ->
      state.lexer <- String;
      string_token stream state text (pos + 1)
  | '/' when ascii_at text (pos + 1) = '/' ->
      Stream.skip_to_end stream;
      comment_style_token
  | '/' when ascii_at text (pos + 1) = '*' ->
      state.lexer <- Block_comment;
      comment_token stream state text (pos + 2)
  | _ ->
      let stop = number_end text pos in
      if stop >= 0 then finish stop number_token
      else
        let stop = scan operator text pos in
        if stop > pos then finish stop meta_token
        else
          let stop = scan identifier text pos in
          if stop > pos then
            finish stop (classify_identifier text (Stream.start stream) stop)
          else if pos < Text.length text then finish (pos + 1) empty_token
          else empty_token

let push state kind stream =
  state.context <-
    {
      kind;
      indented_at_open = state.indented;
      column = Stream.column stream;
      alignment = Undecided;
      previous = Some state.context;
    }

let pop state =
  let context = state.context in
  match context.previous with
  | None -> ()
  | Some previous ->
      (match context.kind with
      | Bracket _ -> state.indented <- context.indented_at_open
      | _ -> ());
      state.context <- previous

let pop_statements state =
  pop state;
  while state.context.kind = Statement do
    pop state
  done

let closes_word matches = function
  | Block closer -> matches closer
  | Fork -> List.exists matches fork_closers
  | Top -> matches "top"
  | Bracket _ | Statement -> false

let handle_action stream state action =
  let context = state.context in
  if context.alignment = Undecided then
    state.context <- { context with alignment = Aligned };
  match action with
  | Mark ch when context.kind = Bracket ch -> pop state
  | Mark ';' when context.kind = Statement -> pop_statements state
  | Word (word, _) when closes_word (String.equal word) context.kind ->
      pop_statements state
  | Mark '(' -> push state (Bracket ')') stream
  | Mark '[' -> push state (Bracket ']') stream
  | Mark '{' -> push state (Bracket '}') stream
  | Mark ':' when context.kind = Block "endcase" -> push state Statement stream
  | Word (_, Starts_statement) -> push state Statement stream
  (* DPI function/task declarations and covergroup samples aren't blocks. *)
  | Word ("function", _)
    when context.kind = Statement || context.kind = Block "endgroup" ->
      ()
  | Word ("task", _) when context.kind = Statement -> ()
  | Word (_, Starts_block kind) -> push state kind stream
  | _ -> ()

(* TL-Verilog follows tl-x.org. The upstream mode is by Steve Hoover. *)
let tlv_prefix_char = function
  (* The upstream regexp's [\*-\+] range includes '*' and '+', but no '-'. *)
  | '~' | '!' | '@' | '#' | '$' | '%' | '^' | '&' | '*' | '+' | '=' | '?' | '/'
  | '\\' | '|' | '\'' | '"' | '<' | '>' ->
      true
  | _ -> false

let tlv_delimiter = function
  | '[' | ']' | '{' | '}' | '(' | ')' | ';' | ':' -> true
  | _ -> false

type tlv_prefix = { width : int; style : string option }

let unknown_prefix = { width = 0; style = None }

let tlv_prefix_styles =
  let styles =
    [
      ("|", "link");
      (">", "property");
      ("$", "variable");
      ("$$", "variable");
      ("?$", "qualifier");
      ("?*", "qualifier");
      ("-", "contentSeparator");
      ("/", "property");
      ("/-", "property");
      ("@", "variableName.special");
      ("@-", "variableName.special");
      ("@++", "variableName.special");
      ("@+=", "variableName.special");
      ("@+=-", "variableName.special");
      ("@--", "variableName.special");
      ("@-=", "variableName.special");
      ("%+", "tag");
      ("%-", "tag");
      ("%", "tag");
      (">>", "tag");
      ("<<", "tag");
      ("<>", "tag");
      ("#", "tag");
      ("^", "attribute");
      ("^^", "attribute");
      ("^!", "attribute");
      ("*", "variable");
      ("**", "variable");
      ("\\", "keyword");
      ("\"", "comment");
    ]
  in
  let table = Hashtbl.create (List.length styles) in
  let longest = ref 0 in
  List.iter
    (fun (prefix, style) ->
      let key =
        String.fold_left (fun key ch -> (key lsl 7) lor Char.code ch) 0 prefix
      in
      let width = String.length prefix in
      Hashtbl.add table key { width; style = Some style };
      longest := max !longest width)
    styles;
  (table, !longest)

let tlv_prefix text start =
  let table, longest = tlv_prefix_styles in
  let rec loop pos key =
    let ch = ascii_at text pos in
    if tlv_prefix_char ch then
      if pos - start = longest then unknown_prefix
      else loop (pos + 1) ((key lsl 7) lor Char.code ch)
    else Hashtbl.find table key
  in
  (* The expression is greedy. A run longer than the longest registered
     prefix cannot match any style, so never rescan its unbounded suffix. *)
  match loop start 0 with
  | result -> result
  | exception Not_found -> unknown_prefix

let tlv_scope_start = function
  | '/' | '>' | '-' | '|' | '?' | '@' | '\\' -> true
  | _ -> false

let tlv_unit = 3

let update_tlv_indent state tlv text =
  let indented = state.indented in
  let full_depth = indented / tlv_unit in
  let remainder = indented mod tlv_unit in
  tlv.next_indent <- indented;
  if full_depth < tlv.scopes || (full_depth = tlv.scopes && remainder = 0) then (
    let ch = ascii_at text indented in
    let opens_scope =
      tlv_scope_start ch && (tlv_prefix text indented).width > 0
    in
    if opens_scope then tlv.next_indent <- indented + tlv_unit;
    if Text.length text <> indented then
      (* With statement tracking disabled, the upstream scope array is only
         observed through its length. Fractional depth writes are properties
         instead of elements. The pop loop retains floor(depth) elements. *)
      let registers_scope = opens_scope && (ch <> '\\' || indented = 0) in
      let depth = full_depth + if registers_scope then 1 else 0 in
      if registers_scope && remainder = 0 then tlv.scopes <- depth
      else tlv.scopes <- min tlv.scopes depth)

let tlv_region text was_active =
  let rec scan_region pos active =
    if pos + 2 >= Text.length text then active
    else if ascii_at text pos <> '\\' then scan_region (pos + 1) active
    else if equal_ascii text pos (pos + 3) "\\SV" then false
    else if equal_ascii text pos (pos + 4) "\\TLV" then
      scan_region (pos + 4) true
    else scan_region (pos + 1) active
  in
  scan_region 0 was_active

let m4_start text pos =
  (match ascii_at text pos with 'm' | 'M' -> true | _ -> false)
  && ascii_at text (pos + 1) = '4'

let keyword_special = Some "keyword.special"
let invalid = Some "invalid"
let error_style = Some "error"

let tlv_token stream state tlv text =
  let pos = Stream.pos stream in
  let at_region = pos = 0 && (not tlv.in_comment) && ascii_at text pos = '\\' in
  if at_region then (
    Stream.skip_to_end stream;
    tlv.active <- tlv_region text tlv.active);
  if pos = 0 && not tlv.in_comment then (
    (if tlv.active && (not at_region) && state.indented = 0 then
       let ch = ascii_at text 0 in
       if ch = '!' || ch = ' ' then state.indented <- scan space text 1);
    update_tlv_indent state tlv text);
  let finish stop style =
    Stream.set_pos stream stop;
    style
  in
  if at_region then def
  else if not tlv.active then
    if m4_start text pos then finish (scan word text (pos + 2)) keyword_style
    else None
  else if tlv.in_comment then (
    let stop = comment_end ~single_line:true text pos in
    if stop < 0 then Stream.skip_to_end stream
    else (
      Stream.set_pos stream stop;
      tlv.in_comment <- false);
    comment)
  else
    match ascii_at text pos with
    | '/' when ascii_at text (pos + 1) = '/' ->
        Stream.skip_to_end stream;
        comment
    | '/' when ascii_at text (pos + 1) = '*' ->
        tlv.in_comment <- true;
        finish (pos + 2) comment
    | ch when tlv_prefix_char ch ->
        let prefix = tlv_prefix text pos in
        if prefix.width = 0 then finish (Stream.start stream + 1) None
        else
          let prefix_end = pos + prefix.width in
          let stop = scan word text prefix_end in
          if stop > prefix_end || stop = Text.length text then
            finish stop prefix.style
          else finish (Stream.start stream + 1) None
    | '\t' -> finish (scan tab text (pos + 1)) invalid
    | ch when tlv_delimiter ch ->
        finish (scan tlv_delimiter text (pos + 1)) meta
    | ('m' | 'M') when m4_start text pos -> (
        let mnemonic = pos + 2 in
        match ascii_at text mnemonic with
        | '+' -> finish (scan word text (mnemonic + 1)) keyword_special
        | _ -> finish (scan word text mnemonic) keyword_style)
    | ' ' ->
        let stop = scan space text (pos + 1) in
        finish stop (if stop = Text.length text then error_style else None)
    | ch when word ch -> finish (scan word text (pos + 1)) number
    | _ -> if pos < Text.length text then finish (pos + 1) None else None

let token stream state =
  if Stream.sol stream then (
    let context = state.context in
    if context.alignment = Undecided then
      state.context <- { context with alignment = Unaligned };
    state.indented <- Stream.indentation stream);
  let text = Stream.string stream in
  let override =
    match state.tlv_state with
    | None -> None
    | Some tlv -> tlv_token stream state tlv text
  in
  match override with
  | Some _ -> override
  | None ->
      let pos = Stream.pos stream in
      let after_space = scan_space text pos in
      if after_space > pos then (
        Stream.set_pos stream after_space;
        None)
      else
        let style, action =
          match state.lexer with
          | Base -> base_token stream state text pos
          | String -> string_token stream state text pos
          | Block_comment -> comment_token stream state text pos
        in
        (match action with
        | Inert -> ()
        | _ -> handle_action stream state action);
        style

let indent state text ~unit_width =
  match (state.lexer, state.tlv_state) with
  | (String | Block_comment), _ -> None
  | Base, Some tlv when tlv.active && tlv.next_indent >= 0 ->
      Some tlv.next_indent
  | Base, _ ->
      let first = ascii_at text 0 in
      let context =
        let context = state.context in
        if context.kind = Statement && first = '}' then
          Option.value context.previous ~default:context
        else context
      in
      let closing =
        match context.kind with
        | Bracket ch -> first = ch
        | kind ->
            if not (word first) then false
            else
              let stop = scan word text 1 in
              closes_word (equal_ascii text 0 stop) kind
      in
      Some
        (match context.kind with
        | Statement ->
            context.indented_at_open + if first = '{' then 0 else unit_width
        | Bracket _ when context.alignment = Aligned ->
            context.column + if closing then 0 else 1
        | _ -> context.indented_at_open + if closing then 0 else unit_width)

let electric_closers =
  List.concat_map
    (function
      | _, Block closer -> [ closer ] | _, Fork -> fork_closers | _ -> [])
    block_pairs

let electric_input text =
  let stop = Text.length text in
  let rec has_bracket pos =
    pos < stop && (bracket (ascii_at text pos) || has_bracket (pos + 1))
  in
  has_bracket 0
  || List.exists
       (fun word ->
         let start = stop - String.length word in
         start >= 0 && equal_ascii text start stop word)
       electric_closers

let language_data =
  (* The unused TLV hook does not override the published indentOnInput. *)
  Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input:electric_input
    ~electric_input:(Mode.Pattern electric_input) []

let start_state tlv unit_width =
  {
    lexer = Base;
    context =
      {
        kind = Top;
        indented_at_open = -unit_width;
        column = 0;
        alignment = Unaligned;
        previous = None;
      };
    indented = 0;
    tlv_state =
      (if tlv then
         Some
           { active = true; next_indent = -1; in_comment = false; scopes = 0 }
       else None);
  }

let copy_state state =
  let copy tlv =
    {
      active = tlv.active;
      next_indent = tlv.next_indent;
      in_comment = tlv.in_comment;
      scopes = tlv.scopes;
    }
  in
  (* Context frames are immutable. A pending alignment decision in a copy
     replaces its own top frame without mutating a saved checkpoint. *)
  let tlv_state = Option.map copy state.tlv_state in
  { state with tlv_state }

let make tlv =
  Mode.Parser.create ~name:"verilog" ~start_state:(start_state tlv) ~copy_state
    ~indent ~language_data token

let verilog = make false
let tlv = make true
