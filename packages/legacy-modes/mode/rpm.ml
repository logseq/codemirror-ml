(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type email_miss = { line : Text.t; first : int; stop : int }
type changes_state = { mutable email_miss : email_miss option }

let empty_changes_state _ = { email_miss = None }

type spec_state = {
  mutable control_flow : bool;
  mutable macro_parameters : bool;
}

(* The upstream character classes and literals are all ASCII and reject NUL. *)
let ascii_at line index =
  if index < 0 || index >= Text.length line then '\000'
  else
    let code = Text.get line index in
    if code < 128 then Char.chr code else '\000'

let rec scan line from accepts =
  if accepts (ascii_at line from) then scan line (from + 1) accepts else from

let digit = function '0' .. '9' -> true | _ -> false
let upper = function 'A' .. 'Z' -> true | _ -> false

let word = function
  | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_' -> true
  | _ -> false

let preamble_char = function
  | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '(' | ')' -> true
  | _ -> false

let email_local = function '+' | '.' | '-' -> true | ch -> word ch
let email_domain = function '.' | '-' -> true | ch -> word ch
let macro_body = function ' ' | '-' | ':' | '!' -> true | ch -> word ch

let rec prefix_equal line from literal length index =
  index = length
  || ascii_at line (from + index) = literal.[index]
     && prefix_equal line from literal length (index + 1)

let starts_with line from literal =
  prefix_equal line from literal (String.length literal) 0

let rec prefix_end line from = function
  | [] -> from
  | literal :: rest ->
      if starts_with line from literal then from + String.length literal
      else prefix_end line from rest

(* Both StringStream match forms index negative cursors from the end of the
   line. Matching advances the original cursor by the length of the match. *)
let match_start line pos =
  if pos < 0 then max 0 (Text.length line + pos) else pos

let consume stream from stop =
  Stream.set_pos stream (Stream.pos stream + (stop - from))

let emit stream from stop style =
  consume stream from stop;
  style

let plain stream =
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1);
  None

let weekdays = [ "Mon"; "Tue"; "Wed"; "Thu"; "Fri"; "Sat"; "Sun" ]

let months =
  [
    "Jan";
    "Feb";
    "Mar";
    "Apr";
    "May";
    "Jun";
    "Jul";
    "Aug";
    "Sep";
    "Oct";
    "Nov";
    "Dec";
  ]

let two_digits line from =
  digit (ascii_at line from) && digit (ascii_at line (from + 1))

let header_end line =
  if
    prefix_end line 0 weekdays = 0
    || ascii_at line 3 <> ' '
    || prefix_end line 4 months = 4
    || ascii_at line 7 <> ' '
  then 0
  else
    let day = if ascii_at line 8 = ' ' then 9 else 8 in
    let day_end =
      if digit (ascii_at line (day + 1)) then day + 2 else day + 1
    in
    let hour = day_end + 1 in
    let minute = hour + 3 in
    if
      (not (digit (ascii_at line day)))
      || ascii_at line day_end <> ' '
      || (not (two_digits line hour))
      || ascii_at line (hour + 2) <> ':'
      || not (two_digits line minute)
    then 0
    else
      let minute_end = minute + 2 in
      let time_end =
        if ascii_at line minute_end = ':' && two_digits line (minute_end + 1)
        then minute_end + 3
        else minute_end
      in
      let zone = time_end + 1 in
      let zone_end =
        if upper (ascii_at line (zone + 3)) then zone + 4 else zone + 3
      in
      let year = zone_end + 1 in
      if
        ascii_at line time_end = ' '
        && upper (ascii_at line zone)
        && upper (ascii_at line (zone + 1))
        && upper (ascii_at line (zone + 2))
        && ascii_at line zone_end = ' '
        && two_digits line year
        && two_digits line (year + 2)
        && starts_with line (year + 4) " - "
      then year + 7
      else 0

let cached_email_miss state line from =
  match state.email_miss with
  | None -> false
  | Some miss when miss.line == line && from < miss.stop -> from >= miss.first
  | Some _ ->
      state.email_miss <- None;
      false

let email_end state line from =
  let local_end = scan line from email_local in
  if
    ascii_at line local_end = '@'
    && email_domain (ascii_at line (local_end + 1))
  then scan line (local_end + 2) email_domain
  else (
    (* Any later start in the same local-part run reaches the same failure. *)
    if local_end > from + 1 then
      state.email_miss <- Some { line; first = from; stop = local_end };
    from)

let token_changes stream state =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  let from = match_start line pos in
  let first = ascii_at line from in
  let missed = cached_email_miss state line from in
  let style =
    if pos = 0 && first = '-' && scan line 0 (Char.equal '-') = Text.length line
    then emit stream 0 (Text.length line) (Some "tag")
    else
      let header = if pos = 0 && upper first then header_end line else 0 in
      if header > 0 then emit stream 0 header (Some "tag")
      else
        let stop =
          if email_local first && not missed then email_end state line from
          else from
        in
        if stop > from then emit stream from stop (Some "string")
        else plain stream
  in
  if Stream.eol stream then state.email_miss <- None;
  style

let rpm_changes =
  Mode.Parser.create ~name:"rpmchanges" ~start_state:empty_changes_state
    ~copy_state:empty_changes_state token_changes

let sections =
  [
    "debug_package";
    "package";
    "description";
    "prep";
    "build";
    "install";
    "files";
    "clean";
    "changelog";
    "preinstall";
    "preun";
    "postinstall";
    "postun";
    "pretrans";
    "posttrans";
    "pre";
    "post";
    "triggerin";
    "triggerun";
    "verifyscript";
    "check";
    "triggerpostun";
    "triggerprein";
    "trigger";
  ]

let section_end line from =
  let first = from + 1 in
  let stop = prefix_end line first sections in
  if stop > first then stop else from

let architectures =
  let by_initial = Array.make 128 [] in
  List.iter
    (fun (initial, names) -> by_initial.(Char.code initial) <- names)
    [
      ('a', [ "alphaev6"; "alpha" ]);
      ('h', [ "hppa" ]);
      ('i', [ "i386"; "i586"; "i686"; "ia64" ]);
      ('m', [ "mipsel" ]);
      ('n', [ "noarch" ]);
      ('p', [ "ppc64le"; "ppc64"; "ppc" ]);
      ('s', [ "s390x"; "s390"; "sparc64"; "sparcv9"; "sparc" ]);
      ('x', [ "x86_64" ]);
    ];
  by_initial

let arch_end line from initial =
  prefix_end line from architectures.(Char.code initial)

let operator_end line from = function
  | '!' | '?' -> from + 1
  | '<' | '>' -> if ascii_at line (from + 1) = '=' then from + 2 else from + 1
  | ('=' | '&' | '|') as ch when ascii_at line (from + 1) = ch -> from + 2
  | _ -> from

let braced_end line from first accepts =
  let stop = scan line first accepts in
  if stop > first && ascii_at line stop = '}' then stop + 1 else from

let variable_end line from =
  let first = from + 1 in
  if ascii_at line first = '{' then braced_end line from (first + 1) word
  else
    let stop = scan line first word in
    if stop > first then stop else from

let braced_macro_end line from =
  if ascii_at line (from + 1) <> '{' then from
  else
    let first = if ascii_at line (from + 2) = '?' then from + 3 else from + 2 in
    braced_end line from first macro_body

let emit_and_clear_at_eol stream state from stop style =
  consume stream from stop;
  if Stream.eol stream then state.control_flow <- false;
  style

let token_spec_macros stream state line from first =
  let macro_end = if first = '%' then scan line (from + 1) word else from in
  if macro_end > from + 1 then (
    consume stream from macro_end;
    let pos = Stream.pos stream in
    if ascii_at line (match_start line pos) = '(' then (
      Stream.set_pos stream (pos + 1);
      state.macro_parameters <- true);
    Some "keyword")
  else if state.macro_parameters && digit first then
    emit stream from (scan line from digit) (Some "number")
  else if state.macro_parameters && first = ')' then (
    state.macro_parameters <- false;
    emit stream from (from + 1) (Some "keyword"))
  else
    let braced = if first = '%' then braced_macro_end line from else from in
    if braced > from then
      emit_and_clear_at_eol stream state from braced (Some "def")
    else plain stream

let token_spec_body stream state line from first =
  let operator =
    if state.control_flow then operator_end line from first else from
  in
  if operator > from then emit stream from operator (Some "operator")
  else if state.control_flow && digit first then
    emit stream from (scan line from digit) (Some "number")
  else (
    if state.control_flow && Stream.eol stream then state.control_flow <- false;
    let arch = arch_end line from first in
    if arch > from then
      emit_and_clear_at_eol stream state from arch (Some "number")
    else token_spec_macros stream state line from first)

let simple_controls = [ "%else"; "%endif" ]
let complex_controls = [ "%ifnarch"; "%ifarch"; "%if" ]

let token_spec_controls stream state line from first =
  let simple =
    if first = '%' then prefix_end line from simple_controls else from
  in
  if simple > from then emit stream from simple (Some "keyword")
  else
    let complex =
      if first = '%' then prefix_end line from complex_controls else from
    in
    if complex > from then (
      state.control_flow <- true;
      emit stream from complex (Some "keyword"))
    else token_spec_body stream state line from first

let token_spec stream state =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  let current = ascii_at line pos in
  if current = '#' then (
    Stream.skip_to_end stream;
    Some "comment")
  else
    let from = match_start line pos in
    let first = if pos < 0 then ascii_at line from else current in
    let preamble = if pos = 0 then scan line from preamble_char else from in
    if preamble > from && ascii_at line preamble = ':' then
      emit stream from (preamble + 1) (Some "header")
    else
      let section =
        if pos = 0 && first = '%' then section_end line from else from
      in
      if section > from then emit stream from section (Some "atom")
      else
        let variable = if first = '$' then variable_end line from else from in
        if variable > from then emit stream from variable (Some "def")
        else token_spec_controls stream state line from first

let rpm_spec =
  Mode.Parser.create ~name:"rpmspec"
    ~start_state:(fun _ -> { control_flow = false; macro_parameters = false })
    ~copy_state:(fun state ->
      {
        control_flow = state.control_flow;
        macro_parameters = state.macro_parameters;
      })
    token_spec
