(* Ported from CodeMirror 5.65.18 mode/rst/rst.js and addon/mode/overlay.js.
   Copyright (c) by Marijn Haverbeke and others. Distributed under the MIT
   license: https://codemirror.net/5/LICENSE *)

module Stream = Mode.Stream
module Text = Mode.Text

module Rx = struct
  let anchored source = Mode.regexp ("^(?:" ^ source ^ ")")
  let strong = anchored {|\*\*[^\*\s](?:[^\*]*[^\*\s])?\*\*|}
  let emphasis = anchored {|\*[^\*\s](?:[^\*]*[^\*\s])?\*|}
  let literal = anchored "\x60\x60[^\x60\\s](?:[^\x60]*[^\x60\\s])\x60\x60"
  let unsigned = {|\d+(?:[.,]\d+)*|}
  let number = anchored unsigned
  let positive = anchored ({|\s\+|} ^ unsigned)
  let negative = anchored ({|\s\-|} ^ unsigned)

  (* The protocol alone is case-insensitive. The rest uses only ASCII classes. *)
  let uri =
    anchored {|[Hh][Tt][Tt][Pp][Ss]?://[\w.-]+\.\w{2,6}(?:/[\w#%&.,/:=?~\-]+)?|}

  let tail = {|\s*|}

  let name_chars space =
    {|[^\W\d_](?:[\w|} ^ space ^ {|!"#$%&'()*+,./:;<=>?\-]*[^\W_])?|}

  let name = name_chars ""
  let ref_name = "(?:" ^ name ^ "|\x60" ^ name_chars {|\s|} ^ "\x60)"
  let footnote = {|(?:\d+|#(?:|} ^ ref_name ^ {|)?|\*)|}
  let substitution = {|\|[^\s|](?:[^|]*[^\s|])?\||}
  let role = ":" ^ name ^ ":"
  let quoted = "\x60[^\x60]+\x60"

  let section =
    anchored "([!'#$%&\"()*+,\\-./:;<=>?@\\[\\]\\\\^_\x60{|}~])\\1{3,}\\s*$"

  let explicit = anchored {|\.\.\s+|}
  let target = anchored ("_(?:" ^ ref_name ^ "|_):")
  let directive = anchored (ref_name ^ "::")

  let substitution_definition =
    anchored (substitution ^ {|\s+|} ^ ref_name ^ "::")

  let note_definition =
    anchored ({|\[(?:|} ^ footnote ^ "|" ^ ref_name ^ {|)\]|} ^ tail)

  let role_prefix = anchored (role ^ quoted)
  let role_suffix = anchored (quoted ^ role)
  let role_only = anchored role
  let substitution_ref = anchored substitution
  let anonymous_suffix = anchored "__?"

  let note_reference =
    anchored ({|\[(?:|} ^ footnote ^ "|" ^ ref_name ^ {|)\]_|})

  let reference = anchored (ref_name ^ "__?")
  let quoted_reference = anchored (quoted ^ "_")
  let role_name = anchored name
  let quoted_text = anchored "[^\x60]+"
  let directive_name = anchored ref_name
  let directive_end = anchored ("::" ^ tail)
  let target_name = anchored (ref_name ^ "|_")
  let target_end = anchored (":" ^ tail)
  let verbatim = anchored ("::" ^ tail ^ "$")
  let example = anchored {|\s+(?:>>>|In \[\d+\]:)\s|}
  let python = anchored ("python" ^ tail ^ "$")
  let latex = anchored ("latex" ^ tail ^ "$")
  let python_prefix = anchored "python"
  let latex_prefix = anchored "(?:math|latex)"
end

let matches rx stream =
  Option.is_some (Mode.match_regexp ~consume:false rx stream)

let consume rx stream = Option.is_some (Mode.match_regexp rx stream)
let literal value stream = Stream.match_string stream (Mode.text value)

let current_unit stream =
  if Stream.eol stream then -1
  else Text.get (Stream.string stream) (Stream.pos stream)

let word = function
  | unit when unit >= 0x30 && unit <= 0x39 -> true
  | unit when unit >= 0x41 && unit <= 0x5a -> true
  | unit when unit >= 0x61 && unit <= 0x7a -> true
  | 0x5f -> true
  | _ -> false

let overlay_patterns =
  [
    (Rx.strong, "strong", true);
    (Rx.emphasis, "emphasis", true);
    (Rx.literal, "string.special", true);
    (Rx.number, "number", false);
    (Rx.positive, "inserted", false);
    (Rx.negative, "deleted", false);
    (Rx.uri, "link", false);
  ]

let overlay stream =
  let can_start = function
    | 0x2a | 0x60 | 0x48 | 0x68 -> true
    | unit when unit >= 0x30 && unit <= 0x39 -> true
    | unit -> Stream.is_whitespace_code_unit unit
  in
  let rec plain () =
    ignore (Stream.next stream);
    if
      (not (Stream.eol stream))
      && not
           (can_start (current_unit stream)
           && List.exists (fun (rx, _, _) -> matches rx stream) overlay_patterns
           )
    then plain ()
  in
  let rec styled = function
    | [] ->
        plain ();
        None
    | (rx, style, boundary) :: rest ->
        if
          consume rx stream
          && ((not boundary) || not (word (current_unit stream)))
        then Some style
        else styled rest
  in
  if can_start (current_unit stream) then styled overlay_patterns
  else (
    plain ();
    None)

type local = Python of Python.state | Stex of Stex.state

let python () = Python (Python.python.start_state 0)
let stex () = Stex (Stex.stex.start_state 0)

let copy_local = function
  | Python local -> Python (Python.python.copy_state local)
  | Stex local -> Stex (Stex.stex.copy_state local)

let embedded_token stream = function
  | Python local -> (
      match Python.python.token stream local with
      | Some "self" -> Some "variableName.special"
      | Some "def" -> Some "variableName.definition"
      | Some "builtin" -> Some "variableName.standard"
      | Some "property" -> Some "propertyName"
      | Some "variable" -> Some "variableName"
      | Some "error" -> Some "invalid"
      | style -> style)
  | Stex local -> (
      match Stex.stex.token stream local with
      | Some "tag" -> Some "tagName"
      | Some "builtin" -> Some "variableName.standard"
      | Some "error" -> Some "invalid"
      | style -> style)

type normal_markup =
  | Prefix_role
  | Suffix_role
  | Role
  | Substitution_ref
  | Quoted_ref

type explicit_markup = Substitution | Directive | Target

type phase =
  | Normal of (normal_markup * int) option
  | Explicit of (explicit_markup * int) option
  | Block of string
  | Embedded of local

type cursor = { mutable until : int; mutable style : string option }

type line = {
  stream : Stream.t;
  last_underscore : int;
  mutable name_run_end : int;
  mutable name_run_underscore : int;
  base : cursor;
  overlay : cursor;
}

type state = {
  mutable phase : phase;
  mutable pending_stex : bool;
  mutable pending_python : bool;
  mutable inline_stex : local option;
  mutable line : line option;
}

let normal = Normal None

let switch state phase =
  state.phase <- phase;
  None

let starts stream unit = current_unit stream = Char.code unit

let consume_style read stream style =
  ignore (read stream);
  Some style

let normal_markup stream state kind stage =
  let next () = state.phase <- Normal (Some (kind, stage + 1)) in
  let read matcher style =
    next ();
    consume_style matcher stream style
  in
  let regex rx = read (consume rx) in
  let delimiter chars = read (literal chars) "meta" in
  let tail () =
    next ();
    ignore (Stream.eat_space stream);
    None
  in
  match (kind, stage) with
  | Prefix_role, 0 | Role, 0 -> delimiter ":"
  | Prefix_role, 1 ->
      if matches Rx.latex_prefix stream then state.pending_stex <- true;
      regex Rx.role_name "keyword"
  | Prefix_role, 2 -> delimiter ":\x60"
  | Prefix_role, 3 -> (
      if state.pending_stex then (
        state.pending_stex <- false;
        state.inline_stex <- Some (stex ()));
      match state.inline_stex with
      | None -> regex Rx.quoted_text "string"
      | Some _ when starts stream '\x60' ->
          next ();
          state.inline_stex <- None;
          None
      | Some local -> embedded_token stream local)
  | Prefix_role, 4 -> delimiter "\x60"
  | Suffix_role, 0 -> delimiter "\x60"
  | Suffix_role, 1 -> regex Rx.quoted_text "string"
  | Suffix_role, 2 -> delimiter "\x60:"
  | Suffix_role, 3 | Role, 1 -> regex Rx.role_name "keyword"
  | Suffix_role, 4 | Role, 2 -> delimiter ":"
  | Prefix_role, 5 | Suffix_role, 5 | Role, 3 -> tail ()
  | Substitution_ref, 0 -> regex Rx.substitution_ref "variableName.special"
  | Substitution_ref, 1 -> regex Rx.anonymous_suffix "link"
  | Quoted_ref, 0 ->
      next ();
      None
  | Quoted_ref, 1 -> read (literal "\x60") "link"
  | Quoted_ref, 2 ->
      next ();
      ignore (consume Rx.quoted_text stream);
      None
  | Quoted_ref, 3 -> read (literal "\x60_") "link"
  | _ -> switch state normal

let explicit_markup stream state kind stage =
  let next () = state.phase <- Explicit (Some (kind, stage + 1)) in
  let regex rx style =
    next ();
    consume_style (consume rx) stream style
  in
  match (kind, stage) with
  | Substitution, 0 -> regex Rx.substitution_ref "variableName.special"
  | Substitution, 1 ->
      next ();
      ignore (Stream.eat_space stream);
      None
  | Substitution, 2 -> regex Rx.directive_name "keyword"
  | Substitution, 3 -> regex Rx.directive_end "meta"
  | Directive, 0 ->
      if matches Rx.latex_prefix stream then state.pending_stex <- true
      else if matches Rx.python_prefix stream then state.pending_python <- true;
      regex Rx.directive_name "keyword"
  | Directive, 1 ->
      let style = regex Rx.directive_end "meta" in
      if consume Rx.latex stream || state.pending_stex then (
        state.pending_stex <- false;
        state.phase <- Embedded (stex ()));
      style
  | Directive, 2 ->
      next ();
      if consume Rx.python stream || state.pending_python then (
        state.pending_python <- false;
        state.phase <- Embedded (python ()));
      None
  | Target, 0 ->
      ignore (literal "_" stream);
      regex Rx.target_name "link"
  | Target, 1 -> regex Rx.target_end "meta"
  | _ -> switch state normal

let stage = function None -> 0 | Some (_, stage) -> stage

(* CM5 tries each pattern in order, even with a pending markup stage. A new
   higher-priority match can therefore use the current stage. *)
let in_stage context kind =
  match context with Some (current, _) -> current = kind | None -> false

let alpha unit = (0x41 <= unit && unit <= 0x5a) || (0x61 <= unit && unit <= 0x7a)

let name_interior unit =
  word unit
  || (unit < 0x80 && String.contains "!\"#$%&'()*+,-./:;<=>?" (Char.chr unit))

(* Reject bare names with no possible underscore before running the regex.
   Cache the whole run so long words before unrelated underscores stay linear. *)
let bare_reference_candidate line stream =
  let from = Stream.pos stream in
  if from >= line.name_run_end then (
    let text = Stream.string stream in
    let length = Text.length text in
    let rec scan pos underscore =
      if pos >= length then (pos, underscore)
      else
        let unit = Text.get text pos in
        if unit = 0x5f then scan (pos + 1) pos
        else if name_interior unit then scan (pos + 1) underscore
        else (pos, underscore)
    in
    let stop, underscore = scan from (-1) in
    line.name_run_end <- stop;
    line.name_run_underscore <- underscore);
  from < line.name_run_underscore

let normal_token line stream state context =
  let at = starts stream in
  let select kind = normal_markup stream state kind (stage context) in
  let pending = in_stage context in
  if Stream.sol stream && matches Rx.example stream then
    switch state (Embedded (python ()))
  else if Stream.sol stream && at '.' && consume Rx.explicit stream then (
    state.phase <- Explicit None;
    Some "meta")
  else if Stream.sol stream && consume Rx.section stream then (
    state.phase <- normal;
    Some "heading")
  else if pending Prefix_role || (at ':' && matches Rx.role_prefix stream) then
    select Prefix_role
  else if pending Suffix_role || (at '\x60' && matches Rx.role_suffix stream)
  then select Suffix_role
  else if pending Role || (at ':' && matches Rx.role_only stream) then
    select Role
  else if
    pending Substitution_ref || (at '|' && matches Rx.substitution_ref stream)
  then select Substitution_ref
  else if at '[' && consume Rx.note_reference stream then (
    state.phase <- normal;
    Some "quote")
  else if
    Stream.pos stream < line.last_underscore
    && (at '\x60'
       || (alpha (current_unit stream) && bare_reference_candidate line stream)
       )
    && consume Rx.reference stream
  then (
    state.phase <- normal;
    if word (current_unit stream) then None else Some "link")
  else if pending Quoted_ref || (at '\x60' && matches Rx.quoted_reference stream)
  then select Quoted_ref
  else if at ':' && consume Rx.verbatim stream then switch state (Block "meta")
  else (
    ignore (Stream.next stream);
    switch state normal)

let explicit_token stream state context =
  let select kind = explicit_markup stream state kind (stage context) in
  let pending = in_stage context in
  if pending Substitution || matches Rx.substitution_definition stream then
    select Substitution
  else if pending Directive || matches Rx.directive stream then select Directive
  else if pending Target || matches Rx.target stream then select Target
  else if consume Rx.note_definition stream then (
    state.phase <- normal;
    Some "quote")
  else (
    ignore (Stream.eat_space stream);
    if Stream.eol stream then switch state normal
    else (
      Stream.skip_to_end stream;
      state.phase <- Block "comment";
      Some "comment"))

let base_token line stream state =
  match state.phase with
  | Normal context -> normal_token line stream state context
  | Explicit context -> explicit_token stream state context
  | Block style ->
      if Stream.eol stream || Stream.eat_space stream then (
        Stream.skip_to_end stream;
        Some style)
      else switch state normal
  | Embedded local ->
      if not (Stream.sol stream) then embedded_token stream local
      else if Stream.eat_space stream then None
      else switch state normal

let last_underscore text =
  let rec search i =
    if i < 0 || Text.get text i = Char.code '_' then i else search (i - 1)
  in
  search (Text.length text - 1)

(* The backdrop and overlay advance independently, and the next boundary
   belongs to whichever tokenizer stops first. Reuse each pending style up to
   its own boundary, even across several steps of the other tokenizer. *)
let token stream state =
  let from = Stream.pos stream in
  let line =
    match state.line with
    | Some line
      when line.stream == stream && line.base.until >= from
           && line.overlay.until >= from ->
        line
    | _ ->
        let cursor () = { until = from; style = None } in
        let line =
          {
            stream;
            last_underscore = last_underscore (Stream.string stream);
            name_run_end = 0;
            name_run_underscore = -1;
            base = cursor ();
            overlay = cursor ();
          }
        in
        state.line <- Some line;
        line
  in
  let advance cursor read =
    if cursor.until = from then (
      Stream.set_pos stream from;
      cursor.style <- read ();
      cursor.until <- Stream.pos stream)
  in
  advance line.base (fun () -> base_token line stream state);
  advance line.overlay (fun () -> overlay stream);
  Stream.set_pos stream (min line.base.until line.overlay.until);
  match (line.base.style, line.overlay.style) with
  | None, style | style, None -> style
  | Some base, Some overlay -> Some (base ^ " " ^ overlay)

let copy_state state =
  let phase =
    match state.phase with
    | Embedded local -> Embedded (copy_local local)
    | phase -> phase
  in
  {
    state with
    phase;
    inline_stex = Option.map copy_local state.inline_stex;
    line = None;
  }

let rst =
  Mode.Parser.create ~name:"rst"
    ~start_state:(fun _ ->
      {
        phase = normal;
        pending_stex = false;
        pending_python = false;
        inline_stex = None;
        line = None;
      })
    ~copy_state token
