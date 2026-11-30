(* Ported from @codemirror/legacy-modes mode/puppet.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Stream.Text

type quotation = Outside | Single_quoted | Double_quoted

type state = {
  mutable in_definition : bool;
  mutable in_include : bool;
  mutable quotation : quotation;
}

let start_state _ =
  { in_definition = false; in_include = false; quotation = Outside }

let copy_state state = { state with quotation = state.quotation }

let unit_at line pos = if pos < Text.length line then Text.get line pos else -1
let at line pos ch = unit_at line pos = Char.code ch
let is_lower ch = ch >= 0x61 && ch <= 0x7a
let is_upper ch = ch >= 0x41 && ch <= 0x5a
let is_digit ch = ch >= 0x30 && ch <= 0x39
let is_lower_word ch = is_lower ch || is_digit ch || ch = 0x5f
let is_word ch = is_lower_word ch || is_upper ch
let is_resource ch = is_word ch || ch = 0x3a
let is_space = Stream.is_whitespace_code_unit

let rec skip line predicate pos =
  if pos < Text.length line && predicate (Text.get line pos) then
    skip line predicate (pos + 1)
  else pos

let skip_space line pos = skip line is_space pos

(* A failed declaration can leave the cursor inside the same [\w:_] run.
   Cache the run and its trailing whitespace to keep this lookahead linear. *)
type resource_run = {
  mutable first : int;
  mutable stop : int;
  mutable before_brace : bool;
}

let resource_cache = Stream.cache_key ()

let resource_run stream line pos =
  let run =
    Stream.memoize_line resource_cache
      (fun _ -> { first = 0; stop = 0; before_brace = false })
      stream
  in
  if pos < run.first || pos >= run.stop then (
    let stop = skip line is_resource pos in
    run.first <- pos;
    run.stop <- stop;
    run.before_brace <- at line (skip_space line stop) '{');
  run

let resource_end stream line pos =
  if is_resource (unit_at line pos) then (resource_run stream line pos).stop
  else pos

let is_declaration stream line pos =
  is_resource (unit_at line pos) && (resource_run stream line pos).before_brace

let styles =
  (* The builtin definition overwrites the atom named file. *)
  [
    ("keyword", "class define site node include import inherits case if else in and elsif default or");
    ("atom", "false true running present absent directory undef");
    ( "builtin",
      "action augeas burst chain computer cron destination dport exec file \
       filebucket group host icmp iniface interface jump k5login limit log_level \
       log_prefix macauthorization mailalias maillist mcx mount nagios_command \
       nagios_contact nagios_contactgroup nagios_host nagios_hostdependency \
       nagios_hostescalation nagios_hostextinfo nagios_hostgroup nagios_service \
       nagios_servicedependency nagios_serviceescalation nagios_serviceextinfo \
       nagios_servicegroup nagios_timeperiod name notify outiface package proto reject \
       resources router schedule scheduled_task selboolean selmodule service source \
       sport ssh_authorized_key sshkey stage state table tidy todest toports tosource \
       user vlan yumrepo zfs zone zpool" );
  ]
  |> List.concat_map (fun (style, words) ->
      List.map (fun word -> (word, style)) (String.split_on_char ' ' words))
  |> Array.of_list
  |> fun entries ->
  Array.sort (fun (a, _) (b, _) -> String.compare a b) entries;
  entries

let word_style line start stop =
  let rec compare_to word pos index =
    if pos = stop || index = String.length word then
      compare (stop - pos) (String.length word - index)
    else
      let order = compare (Text.get line pos) (Char.code word.[index]) in
      if order = 0 then compare_to word (pos + 1) (index + 1) else order
  in
  let rec find low high =
    if low >= high then None
    else
      let mid = low + ((high - low) / 2) in
      let ((word, _) as entry) = styles.(mid) in
      let order = compare_to word start 0 in
      if order = 0 then Some entry
      else if order < 0 then find low mid
      else find (mid + 1) high
  in
  if start = stop then None else find 0 (Array.length styles)

let may_define line pos =
  let name = skip_space line pos in
  if name = pos || name = Text.length line then false
  else
    let stop = skip line (fun ch -> not (is_space ch)) name in
    let brace = skip_space line stop in
    stop < brace && at line brace '{'

let namespace_separator line pos =
  at line pos ':' && at line (pos + 1) ':'

let variable_end line pos =
  let start = if at line pos '{' then pos + 1 else pos in
  let start = if namespace_separator line start then start + 2 else start in
  let rec scan start =
    let lower_stop =
      if is_lower (unit_at line start) then skip line is_lower_word (start + 1)
      else start
    in
    let stop = skip line is_word lower_stop in
    if lower_stop > start && lower_stop = stop
       && namespace_separator line stop && is_word (unit_at line (stop + 2))
    then scan (stop + 2)
    else if stop = start then pos
    else if at line stop '}' then stop + 1
    else stop
  in
  scan start

let token_string stream line state quotation pos =
  let quote = if quotation = Double_quoted then '"' else '\'' in
  let rec scan pos escaped =
    if pos = Text.length line then (
      state.quotation <- quotation;
      pos)
    else if at line pos quote then (
      state.quotation <- Outside;
      pos + 1)
    else if quotation = Double_quoted && at line pos '$' && not escaped then (
      state.quotation <- quotation;
      pos)
    else scan (pos + 1) (at line pos '\\')
  in
  Stream.set_pos stream (scan pos false);
  Some "string"

let ordinary_token stream line state start rest =
  let finish stop style =
    Stream.set_pos stream stop;
    style
  in
  let next = start + 1 in
  let after_space = skip_space line rest in
  let suffix_word_end = skip line is_word after_space in
  if suffix_word_end > after_space && at line suffix_word_end '(' then
    finish suffix_word_end (Some "def")
  else
    let word_end = skip line is_word start in
    let after_word = skip_space line word_end in
    if
      word_end > start && after_word > word_end
      && at line after_word '=' && at line (after_word + 1) '>'
    then finish (if suffix_word_end > after_space then suffix_word_end else rest) (Some "tag")
    else
      match word_style line start word_end with
      | Some (word, style) ->
          if may_define line word_end then state.in_definition <- true;
          if word = "include" then state.in_include <- true;
          finish word_end (Some style)
      | None when word_end > next && is_upper (unit_at line start) ->
          finish (resource_end stream line start) (Some "def")
      | None ->
          if is_declaration stream line start then
            let suffix_end = resource_end stream line after_space in
            finish (if suffix_end > after_space then suffix_end else rest) (Some "def")
          else
            let name_start = if at line next '@' then next + 1 else next in
            if at line start '@' && is_declaration stream line name_start then
              finish name_start (Some "atom")
            else if at line start '#' then (
              Stream.skip_to_end stream;
              Some "comment")
            else if at line start '\'' then token_string stream line state Single_quoted rest
            else if at line start '"' then token_string stream line state Double_quoted rest
            else if at line start '{' || at line start '}' then finish rest (Some "bracket")
            else if at line start '/' then
              let stop = skip line (fun ch -> ch <> Char.code '/') rest in
              finish (if stop < Text.length line then stop + 1 else rest)
                (Some "string.special")
            else if is_digit (unit_at line start) then
              finish (skip line is_digit rest) (Some "number")
            else if at line start '=' then
              finish (if at line rest '>' then rest + 1 else rest) (Some "operator")
            else finish (skip line (fun ch -> is_word ch || ch = 0x2d) rest) None

let token stream state =
  let line = Stream.string stream in
  let start = Stream.pos stream in
  let after_space = skip_space line start in
  if after_space > start then (
    Stream.set_pos stream after_space;
    None)
  else if Stream.eol stream then None
  else
    let next = start + 1 in
    if at line start '$' then (
      let stop = variable_end line next in
      Stream.set_pos stream stop;
      if stop = next then Some "error"
      else if state.quotation = Outside then Some "variable"
      else Some "variableName.special")
    else if state.quotation <> Outside then
      token_string stream line state state.quotation start
    else
      let def_start = if state.in_definition then skip_space line next else next in
      let def_end =
        if state.in_definition then resource_end stream line def_start else def_start
      in
      if def_end > def_start then (
        Stream.set_pos stream (skip_space line def_end);
        Some "def")
      else
        let rest =
          if state.in_definition then (
            state.in_definition <- false;
            if def_start > next && at line def_start '{' then def_start + 1
            else next)
          else next
        in
        if state.in_include then (
          state.in_include <- false;
          let word_start = skip_space line rest in
          let stop = skip line (fun ch -> not (is_space ch)) word_start in
          Stream.set_pos stream (if stop > word_start then skip_space line stop else rest);
          Some "def")
        else ordinary_token stream line state start rest

let puppet = Mode.Parser.create ~name:"puppet" ~start_state ~copy_state token
