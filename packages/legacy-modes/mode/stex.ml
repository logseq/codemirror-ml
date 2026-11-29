(* Ported from @codemirror/legacy-modes mode/stex.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin>
   and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type plugin_kind = Import_module | Document_class | Atom
type argument = Waiting | First | Second | Later
type plugin = { kind : plugin_kind; mutable argument : argument }

type frame = {
  plugin : plugin option;
  nearest_plugin : plugin option;
  parent : frame option;
}

type math_end = No_delimiter | Dollar | Double_dollar | Square | Paren

type phase =
  | Normal of frame option
  | Begin_params of frame
  | Math of math_end * frame option

type state = { mutable phase : phase }

let named_commands =
  [
    ("importmodule", Import_module);
    ("documentclass", Document_class);
    ("usepackage", Atom);
    ("begin", Atom);
    ("end", Atom);
    ("label", Atom);
    ("ref", Atom);
    ("eqref", Atom);
    ("cite", Atom);
    ("bibitem", Atom);
    ("Bibitem", Atom);
    ("RBibitem", Atom);
  ]

let tag = Some "tag"
let bracket = Some "bracket"
let atom = Some "atom"
let keyword = Some "keyword"
let error = Some "error"

let push parent plugin =
  let nearest_plugin =
    match (plugin, parent) with
    | None, Some frame -> frame.nearest_plugin
    | _ -> plugin
  in
  { plugin; nearest_plugin; parent }

let open_argument frame =
  Option.iter
    (fun plugin ->
      plugin.argument <-
        (match plugin.argument with
        | Waiting -> First
        | First -> Second
        | Second | Later -> Later))
    frame.plugin

let identifier_style = function
  | Some { nearest_plugin = Some { kind = Import_module; argument = First }; _ }
    ->
      Some "string"
  | Some
      { nearest_plugin = Some { kind = Import_module; argument = Second }; _ }
    ->
      Some "builtin"
  | Some
      { nearest_plugin = Some { kind = Document_class; argument = Second }; _ }
  | Some { nearest_plugin = Some { kind = Atom; argument = First }; _ } ->
      atom
  | _ -> None

let code_unit line pos =
  if pos < 0 || pos >= Text.length line then -1 else Text.get line pos

let slice_pos line pos =
  let length = Text.length line in
  if pos < 0 then max 0 (length + pos) else min pos length

let advance stream width = Stream.set_pos stream (Stream.pos stream + width)

let next_unit stream line =
  let pos = Stream.pos stream in
  if pos < Text.length line then advance stream 1;
  code_unit line pos

let rec scan line predicate pos =
  if predicate (code_unit line pos) then scan line predicate (pos + 1) else pos

let ascii_letter unit =
  (unit >= 0x41 && unit <= 0x5a) || (unit >= 0x61 && unit <= 0x7a)

let digit unit = unit >= 0x30 && unit <= 0x39
let ascii_command unit = ascii_letter unit || unit = 0x40

let normal_command unit =
  ascii_command unit
  || (unit >= 0x00c0 && unit <= 0x1fff)
  || (unit >= 0x2060 && unit <= 0xffff)

let word unit = ascii_letter unit || digit unit || unit = 0x5f
let normal_word unit = word unit || unit = 0x2d
let normal_number unit = word unit || unit = 0x2e || unit = 0x25

let escaped = function
  | 0x24 | 0x26 | 0x25 | 0x23 | 0x7b | 0x7d | 0x5f -> true (* $&%#{}_ *)
  | _ -> false

let spacing_escape = function
  | 0x2c | 0x3b | 0x21 | 0x2f -> true (* ,;!/ *)
  | _ -> false

let math_punctuation = function
  | 0x2b | 0x2d | 0x3c | 0x3e | 0x7c | 0x3d | 0x2c | 0x2f | 0x40 | 0x21 | 0x2a
  | 0x3a | 0x3b | 0x27 | 0x22 | 0x60 | 0x7e | 0x23 | 0x3f ->
      true
  | _ -> false

let command_plugin stream line =
  (* The upstream lookup drops the first code unit of StringStream.current(),
     whose start can precede the backslash when called directly. *)
  let from = slice_pos line (Stream.start stream) + 1 in
  let length = slice_pos line (Stream.pos stream) - from in
  let rec same name index =
    index = length
    || Text.get line (from + index) = Char.code name.[index]
       && same name (index + 1)
  in
  let rec find = function
    | [] -> None
    | (name, kind) :: rest ->
        if String.length name = length && same name 0 then
          Some { kind; argument = Waiting }
        else find rest
  in
  find named_commands

let open_math stream state stack ending width =
  advance stream width;
  state.phase <- Math (ending, stack);
  keyword

let line_comment stream =
  Stream.skip_to_end stream;
  Some "comment"

let normal_text stream state stack line =
  match next_unit stream line with
  | 0x25 -> line_comment stream (* % *)
  | 0x7d | 0x5d -> (
      (* } ] *)
      match stack with
      | None -> error
      | Some frame ->
          state.phase <- Begin_params frame;
          bracket)
  | 0x7b | 0x5b ->
      (* { [ *)
      state.phase <- Normal (Some (push stack None));
      bracket
  | unit when digit unit ->
      Stream.set_pos stream (scan line normal_number (Stream.pos stream));
      atom
  | _ ->
      Stream.set_pos stream (scan line normal_word (Stream.pos stream));
      identifier_style stack

let normal stream state stack =
  let line = Stream.string stream in
  let from = slice_pos line (Stream.pos stream) in
  match code_unit line from with
  | 0x5c -> (
      (* \ *)
      match code_unit line (from + 1) with
      | unit when normal_command unit ->
          advance stream (scan line normal_command (from + 2) - from);
          state.phase <- Begin_params (push stack (command_plugin stream line));
          tag
      | unit when escaped unit || spacing_escape unit || unit = 0x5c ->
          advance stream 2;
          tag
      | 0x5b -> open_math stream state stack Square 2
      | 0x28 -> open_math stream state stack Paren 2
      | _ -> normal_text stream state stack line)
  | 0x24 when code_unit line (from + 1) = 0x24 ->
      open_math stream state stack Double_dollar 2
  | 0x24 -> open_math stream state stack Dollar 1
  | _ -> normal_text stream state stack line

let closing_width ending line from unit =
  match ending with
  | Dollar when unit = 0x24 -> 1
  | Double_dollar when unit = 0x24 && code_unit line (from + 1) = 0x24 -> 2
  | Square when unit = 0x5c && code_unit line (from + 1) = 0x5d -> 2
  | Paren when unit = 0x5c && code_unit line (from + 1) = 0x29 -> 2
  | _ -> 0

let math_number stream line from =
  let stop = scan line digit from in
  let stop =
    if code_unit line stop = 0x2e then scan line digit (stop + 1) else stop
  in
  advance stream (stop - from);
  Some "number"

let math_text stream line =
  match next_unit stream line with
  | 0x7b | 0x7d | 0x5b | 0x5d | 0x28 | 0x29 -> bracket (* {}[]() *)
  | 0x25 -> line_comment stream
  | _ -> error

let math stream state ending stack =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let from = slice_pos line (Stream.pos stream) in
    let unit = code_unit line from in
    let width = closing_width ending line from unit in
    if width <> 0 then (
      advance stream width;
      state.phase <- Normal stack;
      keyword)
    else
      match unit with
      | 0x5c -> (
          match code_unit line (from + 1) with
          | next when ascii_command next ->
              advance stream (scan line ascii_command (from + 2) - from);
              tag
          | next when escaped next || spacing_escape next ->
              advance stream 2;
              tag
          | _ -> math_text stream line)
      | unit when ascii_letter unit ->
          advance stream (scan line ascii_letter (from + 1) - from);
          Some "variableName.special"
      | 0x5e | 0x5f | 0x26 ->
          (* ^_& *)
          advance stream 1;
          tag
      | unit when math_punctuation unit ->
          advance stream 1;
          None
      | unit when digit unit -> math_number stream line from
      | 0x2e when digit (code_unit line (from + 1)) ->
          math_number stream line from
      | _ -> math_text stream line

let begin_params stream state frame =
  match code_unit (Stream.string stream) (Stream.pos stream) with
  | 0x7b | 0x5b ->
      open_argument frame;
      advance stream 1;
      state.phase <- Normal (Some frame);
      bracket
  | 0x20 | 0x09 | 0x0d ->
      advance stream 1;
      None
  | _ ->
      state.phase <- Normal frame.parent;
      normal stream state frame.parent

let token stream state =
  match state.phase with
  | Normal stack -> normal stream state stack
  | Begin_params frame -> begin_params stream state frame
  | Math (ending, stack) -> math stream state ending stack

(* Upstream slices the command stack while sharing its mutable plugins.
   Immutable frames also let copies share the stack structure in constant time. *)
let copy_state state = { phase = state.phase }
let blank_line state _ = state.phase <- Normal None
let language_data = Mode.data ~line:"%" []

let make initial =
  Mode.Parser.create ~name:"stex" ~blank_line ~language_data
    ~start_state:(fun _ -> { phase = initial })
    ~copy_state token

let stex = make (Normal None)
let stex_math = make (Math (No_delimiter, None))
