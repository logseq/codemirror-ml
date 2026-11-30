(* Ported from CodeMirror Legacy Modes 6.5.5, mode/simple-mode.js,
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp
module States = Map.Make (String)
module Key = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let mode_name = Key.create ()
let merge_tokens = Key.create ()
let dont_indent_states = Key.create ()

type pattern = { source : string; flags : string; suffix_independent : bool }

let regexp ?(flags = "") ?(suffix_independent = false) source =
  { source; flags; suffix_independent }

type matches = {
  input : Text.t;
  captures : Text.t option array;
  groups : (Text.t * Text.t option) list option;
}

type computed = No_style | Name of string | Names of string option list

type token =
  | Unstyled
  | Style of string
  | Captures of string option list
  | Compute of (matches -> computed)

type transition = Stay | Next of string | Push of string | Pop

type rule = {
  pattern : pattern;
  token : token;
  sol : bool;
  transition : transition;
  indent : bool;
  dedent : bool;
  dedent_if_line_start : bool;
}

let empty_pattern = regexp ~suffix_independent:true ""

let rule ?(regexp = empty_pattern) ?(token = Unstyled) ?(sol = false)
    ?(transition = Stay) ?(indent = false) ?(dedent = false)
    ?(dedent_if_line_start = true) () =
  let transition = match transition with Next "" | Push "" -> Stay | t -> t in
  {
    pattern = regexp;
    token;
    sol;
    transition;
    indent;
    dedent;
    dedent_if_line_start;
  }

type error =
  | Duplicate_state of string
  | Undefined_state of string
  | Invalid_regexp of string * Regexp.compile_error

type expression = Sticky of Regexp.t | Suffix of Regexp.t

type compiled_rule = {
  rule : rule;
  expression : expression;
  styles : string option array;
}

type phase = {
  rules : compiled_rule array;
  dedents : expression array;
  dont_indent : bool;
}

type state = {
  mutable current : string;
  mutable stack : string list;
  mutable indentation : int list;
  mutable pending : (int * string option) list ref option;
  mutable input : (Text.t * Regexp.Utf16.t) option;
}

let regexp_input text = Regexp.Utf16.of_code_units (Text.to_code_units text)

let may_inspect_prefix source =
  let length = String.length source in
  let rec scan index =
    if index = length then false
    else
      match source.[index] with
      | '^' -> true
      | '\\' when index + 1 < length ->
          let escaped = source.[index + 1] in
          escaped = 'b' || escaped = 'B' || scan (index + 2)
      | '('
        when index + 3 < length
             && source.[index + 1] = '?'
             && source.[index + 2] = '<'
             && (source.[index + 3] = '=' || source.[index + 3] = '!') ->
          true
      | _ -> scan (index + 1)
  in
  scan 0

let compile rule =
  let { source; flags; suffix_independent } = rule.pattern in
  let unicode = String.contains flags 'u' in
  let sticky =
    (not unicode) && (suffix_independent || not (may_inspect_prefix source))
  in
  let flags =
    (if String.contains flags 'i' then "i" else "")
    ^ if sticky then "y" else if unicode then "u" else ""
  in
  let expression = (if sticky then "(?:" else "^(?:") ^ source ^ ")" in
  let compiled =
    match Text.of_utf8 expression with
    | Ok pattern -> Regexp.compile ~flags (regexp_input pattern)
    | Error _ -> Error (Regexp.Invalid_pattern "malformed UTF-8")
  in
  match compiled with
  | Error error -> Error (Invalid_regexp (source, error))
  | Ok re ->
      let normalize = String.map (function '.' -> ' ' | c -> c) in
      let token =
        match rule.token with
        | Style "" -> Unstyled
        | Style style -> Style (normalize style)
        | token -> token
      in
      let styles =
        match token with
        | Captures styles ->
            Array.of_list (List.map (Option.map normalize) styles)
        | _ -> [||]
      in
      let expression = if sticky then Sticky re else Suffix re in
      Ok { rule = { rule with token }; expression; styles }

let exec input from suffix = function
  | Sticky re ->
      Option.map (fun m -> (m, 0)) (fst (Regexp.exec ~last_index:from re input))
  | Suffix re ->
      Option.map (fun m -> (m, from)) (fst (Regexp.exec re (Lazy.force suffix)))

let suffix input from =
  Regexp.Utf16.sub input ~start:from ~stop:(Regexp.Utf16.length input)

let capture_length matched index =
  match Regexp.capture matched index with
  | None -> 0
  | Some span -> span.stop - span.start

let style_at styles index =
  if index < Array.length styles then styles.(index) else None

let captures_for_callback text from matched base =
  let slice ({ start; stop } : Regexp.span) =
    Text.sub text (base + start) (stop - start)
  in
  let captures =
    Array.init
      (Regexp.capture_count matched + 1)
      (fun i -> Option.map slice (Regexp.capture matched i))
  in
  let groups =
    Option.map
      (List.map (fun (name, span) ->
           let name =
             match Text.of_code_units (Regexp.Utf16.to_code_units name) with
             | Ok name -> name
             | Error _ -> assert false
           in
           (name, Option.map slice span)))
      (Regexp.named_captures matched)
  in
  { input = Text.sub text from (Text.length text - from); captures; groups }

let first_style_unit name =
  if name = "" then None
  else
    let lead = Char.code name.[0] in
    if lead < 0x80 then Some (String.sub name 0 1)
    else if lead < 0xe0 then
      Some (String.sub name 0 (min 2 (String.length name)))
    else if lead < 0xf0 then
      Some (String.sub name 0 (min 3 (String.length name)))
    else if lead <= 0xf4 && String.length name >= 4 then
      (* Preserve the first UTF-16 code unit of an astral style as WTF-8. *)
      let b i = Char.code name.[i] land 0x3f in
      let scalar =
        ((lead land 7) lsl 18) lor (b 1 lsl 12) lor (b 2 lsl 6) lor b 3
      in
      let unit = 0xd800 lor ((scalar - 0x10000) lsr 10) in
      Some
        (String.init 3 (fun i ->
             Char.chr
               (match i with
               | 0 -> 0xed
               | 1 -> 0x80 lor ((unit lsr 6) land 0x3f)
               | _ -> 0x80 lor (unit land 0x3f))))
    else Some (String.sub name 0 1)

let output ~split = function
  | No_style when split ->
      invalid_arg "Simple_mode: capture callback returned no style"
  | No_style -> None
  | Name name -> if split then first_style_unit name else Some name
  | Names [] -> None
  | Names (style :: _) -> style

let split_captures stream state styles count length_at =
  let rec pending index rest =
    if index < 2 then rest
    else
      let length = length_at index in
      let rest =
        if length = 0 then rest
        else (length, style_at styles (index - 1)) :: rest
      in
      pending (index - 1) rest
  in
  state.pending <- Some (ref (pending count []));
  Stream.back_up stream (length_at 0 - length_at 1)

let apply_rule stream state text from matched base { rule; styles; _ } =
  Stream.set_pos stream (Stream.pos stream + capture_length matched 0);
  (match rule.transition with
  | Stay -> ()
  | Next name -> state.current <- name
  | Push name ->
      state.stack <- state.current :: state.stack;
      state.current <- name
  | Pop -> (
      match state.stack with
      | [] -> ()
      | name :: rest ->
          state.stack <- rest;
          state.current <- name));
  if rule.indent then
    state.indentation <-
      (Stream.indentation stream + Stream.indent_unit stream)
      :: state.indentation;
  if rule.dedent then
    state.indentation <-
      (match state.indentation with [] -> [] | _ :: rest -> rest);
  match rule.token with
  | Unstyled -> None
  | Style style -> Some style
  | Captures _ ->
      let count = Regexp.capture_count matched in
      if count > 1 then
        split_captures stream state styles count (capture_length matched);
      style_at styles 0
  | Compute callback ->
      let matches = captures_for_callback text from matched base in
      let computed = callback matches in
      let count = Array.length matches.captures - 1 in
      let split = count > 1 in
      (if split then
         let length_at index =
           match matches.captures.(index) with
           | Some text -> Text.length text
           | None when index = 0 ->
               invalid_arg "Simple_mode: missing whole capture"
           | None -> 0
         in
         split_captures stream state styles count length_at);
      output ~split computed

let line_input text state =
  match state.input with
  | Some (previous, input) when previous == text -> input
  | _ ->
      let input = regexp_input text in
      state.input <- Some (text, input);
      input

let slice_index text pos =
  let length = Text.length text in
  if pos < 0 then max 0 (length + pos) else min length pos

let tokenize phases stream state =
  match state.pending with
  | Some pending -> (
      match !pending with
      | [] ->
          state.pending <- None;
          invalid_arg "Simple_mode: empty pending capture queue"
      | (length, style) :: rest ->
          pending := rest;
          if rest = [] then state.pending <- None;
          Stream.set_pos stream (Stream.pos stream + length);
          style)
  | None ->
      let text = Stream.string stream in
      let from = slice_index text (Stream.pos stream) in
      let input = line_input text state in
      let suffix = lazy (suffix input from) in
      let rules = (States.find state.current phases).rules in
      let rec next index =
        if index = Array.length rules then (
          ignore (Stream.next stream);
          None)
        else
          let rule = rules.(index) in
          if rule.rule.sol && not (Stream.sol stream) then next (index + 1)
          else
            match exec input from suffix rule.expression with
            | None -> next (index + 1)
            | Some (matched, base) ->
                apply_rule stream state text from matched base rule
      in
      next 0

let indentation phases has_indentation state text ~unit_width:_ =
  let phase = States.find state.current phases in
  if (not has_indentation) || phase.dont_indent then None
  else
    let input = lazy (regexp_input text) in
    let rec scan from levels =
      match levels with
      | [] -> Some 0
      | top :: rest ->
          let suffix = lazy (suffix (Lazy.force input) from) in
          let rec next index =
            if index = Array.length phase.dedents then Some top
            else
              match
                exec (Lazy.force input) from suffix phase.dedents.(index)
              with
              | Some (matched, _) when capture_length matched 0 > 0 ->
                  scan (from + capture_length matched 0) rest
              | _ -> next (index + 1)
          in
          next 0
    in
    scan 0 state.indentation

let simple_mode ?name ?(language_data = []) ?merge_tokens:merge
    ?dont_indent_states:excluded ~start states =
  let ( let* ) = Result.bind in
  let excluded_states = Option.value ~default:[] excluded in
  let all_states = ("start", start) :: states in
  let known =
    List.fold_left
      (fun map (name, _) -> States.add name () map)
      States.empty all_states
  in
  let compile_rule rule =
    match rule.transition with
    | (Next name | Push name) when not (States.mem name known) ->
        Error (Undefined_state name)
    | _ -> compile rule
  in
  let rec compile_rules acc = function
    | [] -> Ok (List.rev acc)
    | rule :: rest ->
        let* compiled = compile_rule rule in
        compile_rules (compiled :: acc) rest
  in
  let rec phases result has_indentation = function
    | [] -> Ok (result, has_indentation)
    | (state, rules) :: rest ->
        if States.mem state result then Error (Duplicate_state state)
        else
          let* rules = compile_rules [] rules in
          let dedents =
            List.filter_map
              (fun { rule; expression; _ } ->
                if rule.dedent && rule.dedent_if_line_start then Some expression
                else None)
              rules
          in
          let has_indentation =
            has_indentation
            || List.exists (fun { rule; _ } -> rule.indent || rule.dedent) rules
          in
          let phase =
            {
              rules = Array.of_list rules;
              dedents = Array.of_list dedents;
              dont_indent = List.mem state excluded_states;
            }
          in
          phases (States.add state phase result) has_indentation rest
  in
  let* phases, has_indentation = phases States.empty false all_states in
  let start_state _ =
    {
      current = "start";
      stack = [];
      indentation = [];
      pending = None;
      input = None;
    }
  in
  let copy_state state = { state with input = None } in
  let add key value rest =
    match value with
    | None -> rest
    | Some value -> Data.Value (key, value) :: rest
  in
  let language_data =
    language_data |> add mode_name name |> add merge_tokens merge
    |> add dont_indent_states excluded
  in
  Ok
    (Mode.Parser.create ?name ~language_data ?merge_tokens:merge
       ~indent:(indentation phases has_indentation)
       ~start_state ~copy_state (tokenize phases))

let simple_mode_exn ?name ?language_data ?merge_tokens ?dont_indent_states
    ~start states =
  match
    simple_mode ?name ?language_data ?merge_tokens ?dont_indent_states ~start
      states
  with
  | Ok mode -> mode
  | Error (Duplicate_state name) ->
      invalid_arg ("Simple_mode: duplicate state " ^ name)
  | Error (Undefined_state name) ->
      invalid_arg ("Simple_mode: undefined state " ^ name)
  | Error (Invalid_regexp (source, _)) ->
      invalid_arg ("Simple_mode: invalid regexp " ^ source)
