(* Ported from @codemirror/legacy-modes 6.5.5, mode/erlang.js,
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type kind =
  | Atom
  | Attribute
  | Builtin
  | Close_paren
  | Colon
  | Comment
  | Dot
  | Error
  | Fun_ref
  | Function
  | Group
  | Guard
  | Keyword
  | Macro
  | Number
  | Open_paren
  | Operator
  | Record
  | Separator
  | String_literal
  | Type
  | Unknown
  | Variable
  | Whitespace

type delimiter = Brace | Bracket | Paren | Bits

type marker =
  | After
  | Arrow
  | Begin
  | Case
  | Catch
  | Close of delimiter
  | Comma
  | Double_pipe
  | End
  | Erlang
  | Fun
  | If
  | Module_colon
  | Of
  | Open of delimiter
  | Other
  | Pipe
  | Receive
  | Semicolon
  | Try
  | When

type stack =
  | Empty
  | Entry of {
      marker : marker;
      kind : kind;
      column : int;
      indent : int;
      rest : stack;
      candidates : int;
    }

type quote = Double_quote | Single_quote
type state = { mutable quote : quote option; mutable stack : stack }

let style = function
  | Atom -> Some "atom"
  | Attribute -> Some "attribute"
  | Builtin -> Some "builtin"
  | Comment -> Some "comment"
  | Error -> Some "error"
  | Fun_ref -> Some "meta"
  | Function -> Some "tag"
  | Guard -> Some "property"
  | Keyword -> Some "keyword"
  | Macro -> Some "macroName"
  | Number -> Some "number"
  | Operator -> Some "operator"
  | Record -> Some "bracket"
  | String_literal -> Some "string"
  | Type -> Some "def"
  | Variable -> Some "variable"
  | Close_paren | Colon | Dot | Group | Open_paren | Separator | Unknown
  | Whitespace ->
      None

(* Compare directly against a static ASCII dictionary. No token string or
   UTF-8 conversion is needed, and unpaired surrogates remain code units. *)
let dictionary entries =
  let entries = Array.of_list entries in
  Array.sort (fun (a, _) (b, _) -> String.compare a b) entries;
  entries

let lookup entries ~default text start stop =
  let length = stop - start in
  let compare word =
    let word_length = String.length word in
    let limit = min length word_length in
    let rec loop i =
      if i = limit then length - word_length
      else
        let diff = Text.get text (start + i) - Char.code word.[i] in
        if diff = 0 then loop (i + 1) else diff
    in
    loop 0
  in
  let rec search low high =
    if low >= high then default
    else
      let mid = low + ((high - low) / 2) in
      let word, value = entries.(mid) in
      let order = compare word in
      if order = 0 then value
      else if order < 0 then search low mid
      else search (mid + 1) high
  in
  search 0 (Array.length entries)

let word_set words = List.map (fun word -> (word, true)) words |> dictionary
let member words text start stop = lookup words ~default:false text start stop
let type_words = word_set [ "-type"; "-spec"; "-export_type"; "-opaque" ]

let atom_words =
  let classify kind words = List.map (fun word -> (word, kind)) words in
  dictionary
    (classify Keyword
       [
         "after";
         "begin";
         "catch";
         "case";
         "cond";
         "end";
         "fun";
         "if";
         "let";
         "of";
         "query";
         "receive";
         "try";
         "when";
       ]
    @ classify Operator
        [
          "and";
          "andalso";
          "band";
          "bnot";
          "bor";
          "bsl";
          "bsr";
          "bxor";
          "div";
          "not";
          "or";
          "orelse";
          "rem";
          "xor";
        ])

let guards =
  word_set
    [
      "is_atom";
      "is_binary";
      "is_bitstring";
      "is_boolean";
      "is_float";
      "is_function";
      "is_integer";
      "is_list";
      "is_number";
      "is_pid";
      "is_port";
      "is_record";
      "is_reference";
      "is_tuple";
      "atom";
      "binary";
      "bitstring";
      "boolean";
      "function";
      "integer";
      "list";
      "number";
      "pid";
      "port";
      "record";
      "reference";
      "tuple";
    ]

let bifs =
  word_set
    [
      "abs";
      "adler32";
      "adler32_combine";
      "alive";
      "apply";
      "atom_to_binary";
      "atom_to_list";
      "binary_to_atom";
      "binary_to_existing_atom";
      "binary_to_list";
      "binary_to_term";
      "bit_size";
      "bitstring_to_list";
      "byte_size";
      "check_process_code";
      "contact_binary";
      "crc32";
      "crc32_combine";
      "date";
      "decode_packet";
      "delete_module";
      "disconnect_node";
      "element";
      "erase";
      "exit";
      "float";
      "float_to_list";
      "garbage_collect";
      "get";
      "get_keys";
      "group_leader";
      "halt";
      "hd";
      "integer_to_list";
      "internal_bif";
      "iolist_size";
      "iolist_to_binary";
      "is_alive";
      "is_atom";
      "is_binary";
      "is_bitstring";
      "is_boolean";
      "is_float";
      "is_function";
      "is_integer";
      "is_list";
      "is_number";
      "is_pid";
      "is_port";
      "is_process_alive";
      "is_record";
      "is_reference";
      "is_tuple";
      "length";
      "link";
      "list_to_atom";
      "list_to_binary";
      "list_to_bitstring";
      "list_to_existing_atom";
      "list_to_float";
      "list_to_integer";
      "list_to_pid";
      "list_to_tuple";
      "load_module";
      "make_ref";
      "module_loaded";
      "monitor_node";
      "node";
      "node_link";
      "node_unlink";
      "nodes";
      "notalive";
      "now";
      "open_port";
      "pid_to_list";
      "port_close";
      "port_command";
      "port_connect";
      "port_control";
      "pre_loaded";
      "process_flag";
      "process_info";
      "processes";
      "purge_module";
      "put";
      "register";
      "registered";
      "round";
      "self";
      "setelement";
      "size";
      "spawn";
      "spawn_link";
      "spawn_monitor";
      "spawn_opt";
      "split_binary";
      "statistics";
      "term_to_binary";
      "time";
      "throw";
      "tl";
      "trunc";
      "tuple_size";
      "tuple_to_list";
      "unlink";
      "unregister";
      "whereis";
    ]

let markers =
  dictionary
    [
      ("after", After);
      ("->", Arrow);
      ("begin", Begin);
      ("case", Case);
      ("catch", Catch);
      ("}", Close Brace);
      ("]", Close Bracket);
      (")", Close Paren);
      (">>", Close Bits);
      (",", Comma);
      ("||", Double_pipe);
      ("end", End);
      ("erlang", Erlang);
      ("fun", Fun);
      ("if", If);
      (":", Module_colon);
      ("of", Of);
      ("{", Open Brace);
      ("[", Open Bracket);
      ("(", Open Paren);
      ("<<", Open Bits);
      ("|", Pipe);
      ("receive", Receive);
      (";", Semicolon);
      ("try", Try);
      ("when", When);
    ]

let max_marker_length = 7

let marker text start stop =
  if stop - start > max_marker_length then Other
  else lookup markers ~default:Other text start stop

let is_comma_like = function Comma | Pipe | Double_pipe -> true | _ -> false

(* The newest token is first. Reducing or copying a stack can share its
   unchanged tail. The candidate bits prevent repeated searches for absent
   openers as each unmatched closer is added. Markers match even inside quotes. *)
let search_bit = function
  | Open Brace -> 1 lsl 0
  | Open Bracket -> 1 lsl 1
  | Open Paren -> 1 lsl 2
  | Open Bits -> 1 lsl 3
  | Begin -> 1 lsl 4
  | Case -> 1 lsl 5
  | Fun -> 1 lsl 6
  | If -> 1 lsl 7
  | Receive -> 1 lsl 8
  | Try -> 1 lsl 9
  | When -> 1 lsl 10
  | Arrow -> 1 lsl 11
  | Comma -> 1 lsl 12
  | _ -> 0

let search_mask markers =
  List.fold_left (fun bits mark -> bits lor search_bit mark) 0 markers

let open_mask = search_mask [ Open Brace; Open Bracket; Open Paren; Open Bits ]
let block_mask = search_mask [ Begin; Case; Fun; If; Receive; Try ]
let clause_mask = search_mask [ Case; If; Receive; Try ]
let comma_mask = open_mask lor search_mask [ Begin; Try; When; Arrow; Comma ]
let semicolon_mask = clause_mask lor search_mask [ Fun; When ]
let after_mask = search_mask [ Receive; Try ]

let cons marker kind column indent rest =
  let tail_candidates =
    match rest with Empty -> 0 | Entry tok -> tok.candidates
  in
  let candidates = search_bit marker lor tail_candidates in
  Entry { marker; kind; column; indent; rest; candidates }

let rec find_stack mask = function
  | Entry tok as stack when mask land tok.candidates <> 0 ->
      if mask land search_bit tok.marker <> 0 then stack
      else find_stack mask tok.rest
  | _ -> Empty

let drop_post = function
  | Empty | Entry { kind = Dot; _ } -> Empty
  | Entry
      {
        kind = Fun_ref;
        rest = Entry { marker = Fun; rest = Entry _ as tail; _ };
        _;
      } ->
      tail
  | Entry top as stack -> (
      let keep_matching mask =
        match find_stack mask top.rest with Empty -> stack | suffix -> suffix
      in
      match top.marker with
      | Close delim -> (
          match find_stack (search_bit (Open delim)) top.rest with
          | Empty -> stack
          | Entry { rest; _ } ->
              if delim = Brace then cons Other Group 0 0 rest else rest)
      | End -> (
          match find_stack block_mask top.rest with
          | Empty -> stack
          | Entry { rest; _ } -> rest)
      | Comma -> keep_matching comma_mask
      | Arrow -> (
          let move rest = cons top.marker top.kind top.column top.indent rest in
          match find_stack (search_bit When) top.rest with
          | Entry { rest; _ } -> move rest
          | Empty -> (
              match find_stack clause_mask top.rest with
              | Empty -> stack
              | suffix -> move suffix))
      | Semicolon -> find_stack semicolon_mask top.rest
      | Catch -> keep_matching (search_bit Try)
      | Of -> keep_matching (search_bit Case)
      | After -> keep_matching after_mask
      | _ -> stack)

let push state stream text kind =
  match kind with
  | Comment | Whitespace -> ()
  | _ ->
      let stack =
        match state.stack with
        | Entry { kind = Record; rest = Entry _ as tail; _ } when kind = Dot ->
            tail
        | stack ->
            let stack =
              match stack with
              | Entry { kind = Group; rest = Entry _ as tail; _ } -> tail
              | _ -> stack
            in
            let mark = marker text (Stream.start stream) (Stream.pos stream) in
            cons mark kind (Stream.column stream)
              (Stream.indentation stream)
              stack
      in
      state.stack <- drop_post stack

let ascii_upper c = c >= 0x41 && c <= 0x5a
let ascii_lower c = c >= 0x61 && c <= 0x7a
let ascii_letter c = ascii_upper c || ascii_lower c
let digit c = c >= 0x30 && c <= 0x39
let octal c = c >= 0x30 && c <= 0x37
let radix c = digit c || ascii_letter c
let upper c = ascii_upper c || (c >= 0xc0 && c <= 0xde && c <> 0xd7)
let lower c = ascii_lower c || (c >= 0xdf && c <= 0xff && c <> 0xf7)
let identifier c = upper c || lower c || digit c || c = 0x5f
let anum c = c = 0x40 || identifier c
let at text pos = if pos < Text.length text then Text.get text pos else -1

let rec skip_while test text pos =
  if pos < Text.length text && test (Text.get text pos) then
    skip_while test text (pos + 1)
  else pos

let skip_space = skip_while Stream.is_whitespace_code_unit

let number_end text pos =
  let stop = skip_while digit text pos in
  match at text stop with
  | 0x23 (* # *) ->
      let radix_start = stop + 1 in
      let radix_stop = skip_while radix text radix_start in
      if radix_stop = radix_start then stop else radix_stop
  | 0x2e (* . *) -> (
      let fractional_start = stop + 1 in
      let fractional_stop = skip_while digit text fractional_start in
      if fractional_stop = fractional_start then stop
      else
        match at text fractional_stop with
        | 0x45 | 0x65 ->
            let exponent_start =
              match at text (fractional_stop + 1) with
              | 0x2d | 0x2b -> fractional_stop + 2
              | _ -> fractional_stop + 1
            in
            let exponent_stop = skip_while digit text exponent_start in
            if exponent_stop = exponent_start then fractional_stop
            else exponent_stop
        | _ -> fractional_stop)
  | _ -> stop

let escape_end text pos =
  match at text pos with
  | c when octal c ->
      if not (octal (at text (pos + 1))) then pos + 1
      else if octal (at text (pos + 2)) then pos + 3
      else pos + 2
  | 0x62 | 0x64 | 0x65 | 0x66 | 0x6e | 0x72 | 0x73 | 0x74 | 0x76 | 0x5c | 0x22
  | 0x27 ->
      pos + 1
  | 0x5e when ascii_letter (at text (pos + 1)) -> pos + 2
  | 0x78 when radix (at text (pos + 1)) && radix (at text (pos + 2)) -> pos + 3
  | 0x78 when at text (pos + 1) = 0x7b ->
      let start = pos + 2 in
      let stop = skip_while radix text start in
      if stop > start && at text stop = 0x7d then stop + 1 else pos
  | _ -> pos

let quoted state stream text start quote =
  let delimiter, kind =
    match quote with
    | Double_quote -> (0x22, String_literal)
    | Single_quote -> (0x27, Atom)
  in
  let limit = Text.length text in
  let rec scan pos =
    if pos >= limit then (
      state.quote <- Some quote;
      Stream.set_pos stream limit)
    else
      match Text.get text pos with
      | c when c = delimiter ->
          state.quote <- None;
          Stream.set_pos stream (pos + 1)
      | 0x5c (* \ *) -> scan (pos + 2)
      | _ -> scan (pos + 1)
  in
  scan start;
  kind

let fun_arity text following =
  if at text following <> 0x2f then None
  else
    let arity = skip_space text (following + 1) in
    if digit (at text arity) then Some (arity + 1) else None

let is_local_bif = function
  | Entry { marker = Module_colon; rest; _ } -> (
      match rest with Entry { marker = Erlang; _ } -> true | _ -> false)
  | _ -> true

let classify_atom state stream text start stop =
  Stream.set_pos stream stop;
  let following = skip_space text stop in
  match fun_arity text following with
  | Some finish ->
      Stream.set_pos stream finish;
      Fun_ref
  | None -> (
      match lookup atom_words ~default:Atom text start stop with
      | Atom -> (
          match at text following with
          | 0x28 ->
              if is_local_bif state.stack && member bifs text start stop then
                Builtin
              else if member guards text start stop then Guard
              else Function
          | 0x3a ->
              if marker text start stop = Erlang then Builtin else Function
          | _ -> Atom)
      | kind -> kind)

(* Upstream first recognizes brackets and separators, then the longest
   permitted operator prefix. Every prefix is at most three code units. *)
let punctuation stream text first following =
  let advance kind count =
    Stream.set_pos stream (following + count);
    kind
  in
  let second = at text following in
  match (first, second) with
  | (0x28 | 0x5b | 0x7b), _ -> Open_paren
  | (0x29 | 0x5d | 0x7d), _ -> Close_paren
  | 0x3c, 0x3c -> advance Open_paren 1
  | 0x3e, 0x3e -> advance Close_paren 1
  | 0x2d, 0x3e -> advance Separator 1
  | (0x2c | 0x3b), _ -> Separator
  | 0x3d, (0x3a | 0x2f) when at text (following + 1) = 0x3d ->
      advance Operator 2
  | (0x3d | 0x3e | 0x2f), 0x3d | 0x3d, 0x3c | 0x3c, 0x2d | 0x7c, 0x7c ->
      advance Operator 1
  | (0x3d | 0x2b | 0x2d | 0x2a | 0x2f | 0x3e | 0x3c | 0x21), _ -> Operator
  | _ -> Unknown

let token_base state stream text pos =
  let first = at text pos in
  let next = pos + 1 in
  let consume kind stop =
    Stream.set_pos stream stop;
    kind
  in
  let attribute_start =
    if first = 0x2d && state.stack = Empty then skip_space text next else next
  in
  if first = 0x2d && state.stack = Empty && lower (at text attribute_start) then
    let stop = skip_while identifier text (attribute_start + 1) in
    let kind =
      if member type_words text (Stream.start stream) stop then Type
      else Attribute
    in
    consume kind stop
  else
    match first with
    | -1 -> classify_atom state stream text (Stream.start stream) pos
    | 0x25 -> consume Comment (Text.length text)
    | 0x3a -> consume Colon next
    | 0x3f -> consume Macro (skip_while anum text (skip_space text next))
    | 0x23 -> consume Record (skip_while anum text (skip_space text next))
    | 0x24 -> (
        match at text next with
        | -1 -> consume Number next
        | 0x5c ->
            let start = next + 1 in
            let stop = escape_end text start in
            consume (if stop = start then Error else Number) stop
        | _ -> consume Number (next + 1))
    | 0x2e -> consume Dot next
    | 0x22 -> quoted state stream text next Double_quote
    | 0x27 -> (
        let kind = quoted state stream text next Single_quote in
        match state.quote with
        | Some _ -> kind
        | None -> (
            let following = skip_space text (Stream.pos stream) in
            match fun_arity text following with
            | Some stop -> consume Fun_ref stop
            | None -> (
                match at text following with
                | 0x28 | 0x3a -> Function
                | _ -> kind)))
    | c when upper c || c = 0x5f -> consume Variable (skip_while anum text next)
    | c when lower c ->
        classify_atom state stream text (Stream.start stream)
          (skip_while anum text next)
    | c when digit c -> consume Number (number_end text next)
    | _ ->
        Stream.set_pos stream next;
        punctuation stream text first next

let token stream state =
  let text = Stream.string stream in
  let kind =
    match state.quote with
    | Some quote -> quoted state stream text (Stream.pos stream) quote
    | None ->
        if Stream.eat_space stream then Whitespace
        else token_base state stream text (Stream.pos stream)
  in
  push state stream text kind;
  style kind

let word_after text =
  let stop =
    match at text 0 with
    | c when ascii_lower c ->
        let rec scan pos =
          if pos <= max_marker_length && ascii_lower (at text pos) then
            scan (pos + 1)
          else pos
        in
        scan 1
    | 0x7c when at text 1 = 0x7c -> if at text 2 = 0x7c then 0 else 2
    | 0x7c -> 1
    | 0x3e when at text 1 = 0x3e -> 2
    | 0x2c | 0x7d | 0x5d | 0x29 | 0x28 -> 1
    | _ -> 0
  in
  marker text 0 stop

let column_of mask stack =
  match find_stack mask stack with
  | Entry tok -> Some tok.column
  | Empty -> None

let opening_width = function Open Bits -> 2 | _ -> 1

let rec postcomma_indent unit_width = function
  | Empty -> unit_width
  | Entry { kind = Open_paren; marker; column; _ } ->
      column + opening_width marker
  | Entry tok -> postcomma_indent unit_width tok.rest

let rec default_token newer saw_operator = function
  | Empty -> Empty
  | Entry { kind = Open_paren | Separator | Keyword; _ } as stack ->
      if saw_operator then newer else stack
  | Entry tok as stack ->
      default_token stack (saw_operator || tok.kind = Operator) tok.rest

let indent state text ~unit_width =
  match (state.quote, state.stack) with
  | Some _, _ -> None
  | None, (Empty | Entry { rest = Empty; _ }) -> Some 0
  | None, Entry ({ rest = Entry prev as rest; _ } as curr) -> (
      let after = word_after text in
      if curr.marker = When then Some (curr.column + unit_width)
      else if after = When && prev.kind = Function then
        Some (prev.indent + unit_width)
      else if after = Open Paren && curr.marker = Fun then Some (curr.column + 3)
      else
        let catch_column =
          if after = Catch then column_of (search_bit Try) state.stack else None
        in
        match (catch_column, after) with
        | (Some _ as column), _ -> column
        | None, (End | After | Of) -> column_of block_mask state.stack
        | None, Close _ -> column_of open_mask state.stack
        | None, _ when is_comma_like curr.marker || is_comma_like after ->
            Some (postcomma_indent unit_width rest)
        | None, _ when curr.marker = Arrow ->
            let width =
              if search_bit prev.marker land clause_mask <> 0 then
                2 * unit_width
              else unit_width
            in
            Some (prev.column + width)
        | None, _ when search_bit curr.marker land open_mask <> 0 ->
            Some (curr.column + opening_width curr.marker)
        | None, _ ->
            Some
              (match default_token Empty false state.stack with
              | Entry tok -> tok.column + unit_width
              | Empty -> 0))

let erlang =
  Mode.Parser.create ~name:"erlang"
    ~start_state:(fun _ -> { quote = None; stack = Empty })
    ~copy_state:(fun state -> { quote = state.quote; stack = state.stack })
    ~indent ~language_data:(Mode.data ~line:"%" []) token
