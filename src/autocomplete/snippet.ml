(* Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others *)
(* SPDX-License-Identifier: MIT *)

type text = int array
type position = int

type field_range = { field : int; from : position; to_ : position }
type instance = { lines : text list; ranges : field_range list }

type field = { seq : float option; name : text; mutable index : int }
type field_position = { stop : field; mutable first : int; mutable last : int }
type template_line = { body : text; positions : field_position list }
type template = template_line list

let escape_at text i =
  i + 1 < Array.length text && text.(i) = 0x5c
  && (text.(i + 1) = 0x7b || text.(i + 1) = 0x7d)

let unescape_braces text shift_positions =
  let length = Array.length text in
  let result = Array.make length 0 in
  let rec copy src dst =
    if src = length then Array.sub result 0 dst
    else if escape_at text src then (
      shift_positions src;
      result.(dst) <- text.(src + 1);
      copy (src + 2) (dst + 1))
    else (
      result.(dst) <- text.(src);
      copy (src + 1) (dst + 1))
  in
  copy 0 0

let shift_positions positions after units =
  List.iter (fun pos ->
    if pos.first > after then (
      pos.first <- pos.first - units;
      pos.last <- pos.last - units)) positions

let split_lines text =
  let length = Array.length text in
  let rec scan first i lines =
    if i = length then List.rev (Array.sub text first (i - first) :: lines)
    else if text.(i) = 0x0d || text.(i) = 0x0a then
      let next =
        if text.(i) = 0x0d && i + 1 < length && text.(i + 1) = 0x0a
        then i + 2 else i + 1
      in
      scan next next (Array.sub text first (i - first) :: lines)
    else scan first (i + 1) lines
  in
  scan 0 0 []

let is_digit unit = unit >= 0x30 && unit <= 0x39
let is_brace unit = unit = 0x7b || unit = 0x7d

let rec scan_while text predicate i =
  if i < Array.length text && predicate text.(i)
  then scan_while text predicate (i + 1)
  else i

let ordinal text start stop =
  (* JS coerces the decimal digits to a double, including rounding and overflow. *)
  let digits = String.init (stop - start) (fun i -> Char.chr text.(start + i)) in
  let number = float_of_string digits in
  Some (if number = 0. then 1e9 else number)

let numeric_placeholder line start =
  let digits_end = scan_while line is_digit start in
  if digits_end = start || digits_end = Array.length line then None
  else
    match line.(digits_end) with
    | 0x7d -> Some (digits_end, ordinal line start digits_end, [||], 2)
    | 0x3a ->
        let name_start = digits_end + 1 in
        let close = scan_while line (fun unit -> not (is_brace unit)) name_start in
        if close = Array.length line || line.(close) <> 0x7d then None
        else
          let name = Array.sub line name_start (close - name_start) in
          let prefix = if close = name_start then 2 else 3 + digits_end - start in
          Some (close, ordinal line start digits_end, name, prefix)
    | _ -> None

let named_placeholder line start =
  (* A greedy escaped closing brace can also close the match if the rest
     of the body fails to match. *)
  let rec scan i fallback =
    if i = Array.length line then fallback
    else if escape_at line i then
      let fallback = if line.(i + 1) = 0x7d then Some (i + 1) else fallback in
      scan (i + 2) fallback
    else
      match line.(i) with
      | 0x7d -> Some i
      | 0x7b -> fallback
      | _ -> scan (i + 1) fallback
  in
  Option.map (fun close -> (close, None, Array.sub line start (close - start), 2))
    (scan start None)

let find_placeholder line =
  let rec search i =
    if i + 1 >= Array.length line then None
    else if (line.(i) = 0x24 || line.(i) = 0x23) && line.(i + 1) = 0x7b then
      let start = i + 2 in
      let matched =
        match numeric_placeholder line start with
        | Some _ as result -> result
        | None -> named_placeholder line start
      in
      (match matched with Some result -> Some (i, result) | None -> search (i + 1))
    else search (i + 1)
  in
  search 0

let get_field fields seq name =
  let found =
    List.fold_left (fun found field ->
      let matches =
        match seq, field.seq with
        | Some ord, Some field_ord -> Float.equal ord field_ord
        | Some _, None -> false
        | None, _ ->
            let length = Array.length name in
            length > 0 && length = Array.length field.name
            && Array.for_all2 Int.equal field.name name
      in
      if matches then Some field else found) None !fields
  in
  match found with
  | Some field -> field
  | None ->
      let field = { seq; name; index = 0 } in
      let precedes other =
        match seq, other.seq with
        | None, _ -> true
        | Some ord, Some other_ord -> other_ord < ord
        | Some _, None -> false
      in
      let before, after =
        let rec split before = function
          | other :: rest when precedes other -> split (other :: before) rest
          | after -> before, after
        in
        split [] !fields
      in
      fields := List.rev_append before (field :: after);
      field

let parse template =
  let fields = ref [] in
  let parse_line line =
    let rec loop line positions =
      match find_placeholder line with
      | None ->
          let body = unescape_braces line (fun index -> shift_positions positions index 1) in
          { body; positions = List.rev positions }
      | Some (start, (close, seq, raw_name, prefix)) ->
          let name = unescape_braces raw_name (fun _ -> ()) in
          let stop = get_field fields seq name in
          shift_positions positions start prefix;
          let pos = { stop; first = start; last = start + Array.length name } in
          let after = close + 1 in
          let line = Array.concat [
            Array.sub line 0 start;
            raw_name;
            Array.sub line after (Array.length line - after);
          ] in
          loop line (pos :: positions)
    in
    loop line []
  in
  let lines = List.map parse_line (split_lines template) in
  List.iteri (fun index field -> field.index <- index) !fields;
  lines

let is_whitespace = function
  | 0x09 | 0x0a | 0x0b | 0x0c | 0x0d | 0x20 | 0xa0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff -> true
  | unit -> unit >= 0x2000 && unit <= 0x200a

let instantiate template ~at ~line_text ~indent_unit =
  let base_indent = Array.sub line_text 0 (scan_while line_text is_whitespace 0) in
  let rec collect pos first lines ranges = function
    | [] -> { lines = List.rev lines; ranges = List.rev ranges }
    | { body; positions } :: rest ->
        let line, offset =
          if first then Array.copy body, pos
          else
            let tabs = scan_while body (fun unit -> unit = 0x09) 0 in
            let indent = Array.concat (base_indent :: List.init tabs (fun _ -> indent_unit)) in
            let tail = Array.sub body tabs (Array.length body - tabs) in
            Array.append indent tail, pos + Array.length indent - tabs
        in
        let ranges = List.fold_left (fun ranges field_pos ->
          { field = field_pos.stop.index;
            from = offset + field_pos.first;
            to_ = offset + field_pos.last } :: ranges) ranges positions
        in
        collect (pos + Array.length line + 1) false (line :: lines) ranges rest
  in
  collect at true [] [] template

type selection_range = { anchor : position; head : position }

let select_field ranges field =
  List.filter_map (fun range ->
    if range.field = field then Some { anchor = range.from; head = range.to_ }
    else None) ranges

type active = { instance_ranges : field_range list; current : int }

let active_field active = active.current
let active_ranges active = active.instance_ranges

type association = Before | After
type map_mode = Track_del

type map_position =
  position -> assoc:association -> mode:map_mode -> position option

let map_active (map : map_position) active =
  let rec loop mapped = function
    | [] -> Some { active with instance_ranges = List.rev mapped }
    | range :: rest ->
        let from = map range.from ~assoc:Before ~mode:Track_del in
        let to_ = map range.to_ ~assoc:After ~mode:Track_del in
        match from, to_ with
        | Some from, Some to_ -> loop ({ range with from; to_ } :: mapped) rest
        | None, _ | _, None -> None
  in
  loop [] active.instance_ranges

type state_effect = Set_active of active option

let map_effect map (Set_active active) =
  Set_active (Option.bind active (map_active map))

type dispatch = {
  selection : selection_range list option;
  snippet_effect : state_effect option;
  scroll_into_view : bool;
}

type replacement = { replace_from : position; replace_to : position; insert : text list }

type 'completion application = {
  replacement : replacement;
  dispatch : dispatch;
  picked_completion : 'completion option;
  install_snippet : bool;
}

let has_later ranges field = List.exists (fun range -> range.field > field) ranges

let start template ~at ~to_ ~line_text ~indent_unit ~main ~installed ~completion =
  let { lines; ranges } = instantiate template ~at ~line_text ~indent_unit in
  let main_from = min main.anchor main.head in
  let replace_to = if to_ = main_from then max main.anchor main.head else to_ in
  let has_later = has_later ranges 0 in
  let selection =
    match ranges with [] -> None | _ -> Some (select_field ranges 0)
  in
  let snippet_effect =
    if has_later
    then Some (Set_active (Some { instance_ranges = ranges; current = 0 }))
    else None
  in
  { replacement = { replace_from = at; replace_to; insert = lines };
    dispatch = { selection; snippet_effect; scroll_into_view = true };
    picked_completion = completion;
    install_snippet = has_later && not installed }

let has_next_field active =
  Option.fold ~none:false
    ~some:(fun state -> has_later state.instance_ranges state.current) active

let has_prev_field active =
  Option.fold ~none:false ~some:(fun state -> state.current > 0) active

let move active current =
  let target =
    if has_later active.instance_ranges current then Some { active with current }
    else None
  in
  { selection = Some (select_field active.instance_ranges current);
    snippet_effect = Some (Set_active target);
    scroll_into_view = true }

let next_field = function
  | Some active when has_later active.instance_ranges active.current ->
      Some (move active (active.current + 1))
  | Some _ | None -> None

let prev_field = function
  | Some active when active.current > 0 -> Some (move active (active.current - 1))
  | Some _ | None -> None

let clear = function
  | Some _ ->
      Some { selection = None; snippet_effect = Some (Set_active None);
        scroll_into_view = false }
  | None -> None

let pointer_select active position =
  match active, position with
  | Some state, Some pos ->
      let matched = List.find_opt (fun range -> range.from <= pos && pos <= range.to_)
          state.instance_ranges in
      (match matched with
       | Some range when range.field <> state.current -> Some (move state range.field)
       | Some _ | None -> None)
  | None, _ | Some _, None -> None

let selection_inside active selection =
  List.for_all (fun range ->
    let from = min range.anchor range.head and to_ = max range.anchor range.head in
    List.exists (fun field ->
      field.field = active.current && field.from <= from && field.to_ >= to_)
      active.instance_ranges) selection

let update active ~effects ~changes ~selection =
  match effects with
  | Set_active target :: _ -> target
  | [] ->
      let active =
        match changes with
        | Some map -> Option.bind active (map_active map)
        | None -> active
      in
      match active, selection with
      | Some state, Some selection when not (selection_inside state selection) -> None
      | _ -> active
