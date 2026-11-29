(* Ported from @codemirror/legacy-modes 6.5.5, mode/sparql.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type bracket = Paren | Bracket | Brace
type punctuation = Open of bracket | Close of bracket | Dot
type context_kind = Bracket_context of bracket | Pattern
type alignment = Undecided | Indented | Aligned

type context = {
  kind : context_kind;
  indentation : int;
  mutable column : int;
  mutable alignment : alignment;
}

type state = {
  mutable quote : int option;
  mutable indentation : int;
  mutable context : context list;
  mutable prefix_miss : (T.t * int) option;
}

let code = Char.code
let at text i = if i >= 0 && i < T.length text then T.get text i else -1
let peek stream = at (S.string stream) (S.pos stream)

let next stream =
  let ch = peek stream in
  if ch <> -1 then S.set_pos stream (S.pos stream + 1);
  ch

let ascii_letter ch =
  let lower = ch lor 0x20 in
  lower >= 97 && lower <= 122

let digit ch = ch >= 48 && ch <= 57
let word ch = ascii_letter ch || digit ch || ch = 95

let in_chars chars ch =
  ch >= 0 && ch < 128 && String.contains chars (Char.chr ch)

let scan text test from =
  let rec loop i =
    let ch = at text i in
    if ch <> -1 && test ch then loop (i + 1) else i
  in
  loop from

let eat_while stream test =
  S.set_pos stream (scan (S.string stream) test (S.pos stream))

let close_code = function Paren -> 41 | Bracket -> 93 | Brace -> 125

let punctuation = function
  | 40 -> Some (Open Paren)
  | 91 -> Some (Open Bracket)
  | 123 -> Some (Open Brace)
  | 41 -> Some (Close Paren)
  | 93 -> Some (Close Bracket)
  | 125 -> Some (Close Brace)
  | 46 -> Some Dot
  | _ -> None

let token_literal stream state quote =
  let rec scan escaped =
    match next stream with
    | -1 -> ()
    | ch when ch = quote && not escaped -> state.quote <- None
    | ch -> scan ((not escaped) && ch = 92)
  in
  scan false;
  Some "string"

let push state stream kind =
  state.context <-
    {
      kind;
      indentation = state.indentation;
      column = S.column stream;
      alignment = Undecided;
    }
    :: state.context

let pop state =
  match state.context with
  | [] -> ()
  | cx :: tail ->
      state.indentation <- cx.indentation;
      state.context <- tail

let rec pop_patterns state =
  match state.context with
  | { kind = Pattern; _ } :: _ ->
      pop state;
      pop_patterns state
  | _ -> ()

let create ~name ~bracket_style ~close_outer_pattern token_other =
  (* Both upstream files keep a punctuation cell per mode. A continued
     string uses its current value until the next base token clears it. *)
  let current_punctuation = ref None in
  let base stream state =
    let ch = next stream in
    current_punctuation := punctuation ch;
    if
      ch = 60
      && not (S.is_whitespace_code_unit (peek stream) || peek stream = 61)
    then (
      eat_while stream (fun ch -> not (S.is_whitespace_code_unit ch || ch = 62));
      if peek stream = 62 then ignore (next stream);
      Some "atom")
    else if ch = 34 || ch = 39 then (
      state.quote <- Some ch;
      token_literal stream state ch)
    else if Option.is_some !current_punctuation || ch = 44 || ch = 59 then
      bracket_style
    else if ch = 35 then (
      S.skip_to_end stream;
      Some "comment")
    else token_other stream state ch
  in
  let token stream state =
    if S.sol stream then (
      (match state.context with
      | ({ alignment = Undecided; _ } as cx) :: _ -> cx.alignment <- Indented
      | _ -> ());
      state.indentation <- S.indentation stream;
      state.prefix_miss <- None);
    if S.eat_space stream then (
      if S.eol stream then state.prefix_miss <- None;
      None)
    else
      let style =
        match state.quote with
        | Some quote -> token_literal stream state quote
        | None -> base stream state
      in
      if S.eol stream then state.prefix_miss <- None;
      (match state.context with
      | ({ alignment = Undecided; kind = Bracket_context _; _ } as cx) :: _
        when style <> Some "comment" ->
          cx.alignment <- Aligned
      | _ -> ());
      (match !current_punctuation with
      | Some (Open bracket) -> push state stream (Bracket_context bracket)
      | Some (Close bracket) -> (
          pop_patterns state;
          match state.context with
          | { kind = Bracket_context actual; _ } :: _ when actual = bracket -> (
              pop state;
              match state.context with
              | { kind = Pattern; _ } :: _
                when close_outer_pattern && bracket = Brace ->
                  pop state
              | _ -> ())
          | _ -> ())
      | Some Dot -> (
          match state.context with
          | { kind = Pattern; _ } :: _ -> pop state
          | _ -> ())
      | None -> (
          match (style, state.context) with
          | ( Some
                ( "atom" | "string" | "variable" | "variableName.local"
                | "variableName.special" ),
              { kind = Bracket_context (Brace | Bracket); _ } :: _ ) ->
              push state stream Pattern
          | ( Some
                ( "atom" | "string" | "variable" | "variableName.local"
                | "variableName.special" ),
              ({ kind = Pattern; alignment = Undecided | Indented; _ } as cx)
              :: _ ) ->
              cx.alignment <- Aligned;
              cx.column <- S.column stream
          | _ -> ()));
      style
  in
  let indent state text_after ~unit_width =
    let first = at text_after 0 in
    let rec skip_patterns = function
      | { kind = Pattern; _ } :: tail -> skip_patterns tail
      | context -> context
    in
    let context =
      if first = 93 || first = 125 then skip_patterns state.context
      else state.context
    in
    Some
      (match context with
      | [] -> 0
      | { kind = Pattern; column; _ } :: _ -> column
      | { kind = Bracket_context bracket; alignment; indentation; column } :: _
        -> (
          let closing = first = close_code bracket in
          match alignment with
          | Aligned -> column + if closing then 0 else 1
          | Indented | Undecided ->
              indentation + if closing then 0 else unit_width))
  in
  Mode.Parser.create ~name ~indent ~language_data:(Mode.data ~line:"#" [])
    ~start_state:(fun _ ->
      { quote = None; indentation = 0; context = []; prefix_miss = None })
    ~copy_state:(fun state -> { state with prefix_miss = None })
    token

module Internal = struct
  let create ~name ~bracket_style ~close_outer_pattern token_other =
    create ~name ~bracket_style ~close_outer_pattern (fun stream _ ch ->
        token_other stream ch)
end

let builtin_words =
  "str lang langmatches datatype bound sameterm isiri isuri iri uri bnode \
   count sum min max avg sample group_concat rand abs ceil floor round concat \
   substr strlen replace ucase lcase encode_for_uri contains strstarts strends \
   strbefore strafter year month day hours minutes seconds timezone tz now \
   uuid struuid md5 sha1 sha256 sha384 sha512 coalesce if strlang strdt \
   isnumeric regex exists isblank isliteral a bind"

let keyword_words =
  "base prefix select distinct reduced construct describe ask from named where \
   order limit offset filter optional graph by asc desc as having undef values \
   group minus in not service silent using insert delete union true false with \
   data copy to move add create drop clear load into"

let words, longest_word =
  let table = Hashtbl.create 128 in
  let longest = ref 0 in
  let add style list =
    String.split_on_char ' ' list
    |> List.iter (fun word ->
        Hashtbl.replace table word style;
        longest := max !longest (String.length word))
  in
  add "keyword" keyword_words;
  add "builtin" builtin_words;
  (table, !longest)

let ascii_word_style stream ch =
  if ch < 0 || ch >= 128 || S.pos stream - S.start stream > longest_word then
    None
  else
    let text = S.string stream and first = S.start stream in
    let word =
      String.init
        (S.pos stream - first)
        (fun i -> Char.lowercase_ascii (Char.chr (T.get text (first + i))))
    in
    Hashtbl.find_opt words word

let between first last value = value >= first && value <= last

let variable_start ch =
  word ch || between 0x00c0 0x00d6 ch || between 0x00d8 0x00f6 ch
  || between 0x00f8 0x02ff ch || between 0x0370 0x037d ch
  || between 0x037f 0x1fff ch || between 0x200c 0x200d ch
  || between 0x2070 0x218f ch || between 0x2c00 0x2fef ch
  || between 0x3001 0xd7ff ch || between 0xf900 0xfdcf ch
  || between 0xfdf0 0xfffd ch

let variable_rest ch =
  variable_start ch || ch = 0x00b7 || between 0x0300 0x036f ch
  || between 0x203f 0x2040 ch

let prefix_char ch = word ch || ch = 45
let local_char ch = prefix_char ch || ch = 58

let hex ch =
  let lower = ch lor 0x20 in
  digit ch || (lower >= 97 && lower <= 102)

let eat_local stream =
  let text = S.string stream in
  let rec loop i =
    let ch = at text i in
    if local_char ch then loop (i + 1)
    else if
      ch = 46
      && (prefix_char (at text (i + 1)) || in_chars "\\%" (at text (i + 1)))
    then loop (i + 1)
    else if ch = 92 && in_chars "-\\_~.!$&'()*+,;=/?#@%" (at text (i + 1)) then
      loop (i + 2)
    else if ch = 37 && hex (at text (i + 1)) && hex (at text (i + 2)) then
      loop (i + 3)
    else i
  in
  S.set_pos stream (loop (S.pos stream))

let take_prefix stream state =
  let text = S.string stream and from = S.pos stream in
  match state.prefix_miss with
  | Some (previous, upto) when previous == text && upto >= from -> false
  | _ ->
      let stop = scan text (fun ch -> prefix_char ch || ch = 46) from in
      if at text stop = 58 && (stop = from || at text (stop - 1) <> 46) then (
        S.set_pos stream (stop + 1);
        true)
      else (
        (* A run without a usable colon cannot contain a shorter prefix
           starting later in that run. Cache the failed lookahead for this line. *)
        state.prefix_miss <- Some (text, stop);
        false)

let token_other stream state ch =
  if ch = code '?' && S.is_whitespace_code_unit (peek stream) then
    Some "operator"
  else if ch = code '$' || ch = code '?' then (
    if variable_start (peek stream) then (
      ignore (next stream);
      eat_while stream variable_rest);
    Some "variableName.local")
  else if in_chars "*+-<>=&|^/!?" ch then Some "operator"
  else if ch = code ':' then (
    eat_local stream;
    Some "atom")
  else if ch = code '@' then (
    eat_while stream (fun ch -> ascii_letter ch || digit ch || ch = code '-');
    Some "meta")
  else if ascii_letter ch && take_prefix stream state then (
    eat_local stream;
    Some "atom")
  else (
    eat_while stream word;
    match ascii_word_style stream ch with
    | Some style -> Some style
    | None -> Some "variable")

let sparql =
  create ~name:"sparql" ~bracket_style:(Some "bracket")
    ~close_outer_pattern:true token_other
