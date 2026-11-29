(* Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others *)
(* SPDX-License-Identifier: MIT *)

type text = int array
type position = int

type field_range = { field : int; from : position; to_ : position }
type instance = { lines : text list; ranges : field_range list }

type field = { ordinal : float option; mutable index : int }
type field_position = { stop : field; mutable first : int; mutable last : int }
type template_line = { body : text; positions : field_position list }
type template = template_line list

let escape_at text i =
  i + 1 < Array.length text && text.(i) = 0x5c
  && (text.(i + 1) = 0x7b || text.(i + 1) = 0x7d)

let unescape_braces text shift_positions =
  let length = Array.length text in
  let rec copy src dst =
    if src = length then
      if dst = length then text else Array.sub text 0 dst
    else if escape_at text src then (
      shift_positions src;
      text.(dst) <- text.(src + 1);
      copy (src + 2) (dst + 1))
    else (
      if dst <> src then text.(dst) <- text.(src);
      copy (src + 1) (dst + 1))
  in
  copy 0 0

(* The parser keeps occurrence order separately. This AVL tree groups starts
   that must move together; a node's displacement applies to its children. *)
module Coordinates = struct
  type group = Occurrence of field_position | Together of group * group
  type t = Empty | Node of node
  and node = {
    left : t;
    key : int;
    group : group;
    right : t;
    height : int;
    displacement : int;
  }

  let height = function Empty -> 0 | Node node -> node.height

  let make left key group right =
    Node { left; key; group; right; height = 1 + max (height left) (height right);
      displacement = 0 }

  let move by = function
    | Empty -> Empty
    | Node node as tree ->
        if by = 0 then tree
        else Node { node with key = node.key + by; displacement = node.displacement + by }

  let children node =
    move node.displacement node.left, move node.displacement node.right

  let root = function
    | Empty -> invalid_arg "Snippet.Coordinates.root"
    | Node node -> node

  let balance left key group right =
    if height left > height right + 2 then
      let left = root left in
      let outer, inner = children left in
      if height outer >= height inner then
        make outer left.key left.group (make inner key group right)
      else
        let inner = root inner in
        let before, after = children inner in
        make (make outer left.key left.group before) inner.key inner.group
          (make after key group right)
    else if height right > height left + 2 then
      let right = root right in
      let inner, outer = children right in
      if height outer >= height inner then
        make (make left key group inner) right.key right.group outer
      else
        let inner = root inner in
        let before, after = children inner in
        make (make left key group before) inner.key inner.group
          (make after right.key right.group outer)
    else make left key group right

  let rec join left key group right =
    if height left > height right + 2 then
      let left = root left in
      let before, after = children left in
      balance before left.key left.group (join after key group right)
    else if height right > height left + 2 then
      let right = root right in
      let before, after = children right in
      balance (join left key group before) right.key right.group after
    else make left key group right

  let rec insert key group = function
    | Empty -> make Empty key group Empty
    | Node node ->
        if key = node.key then Node { node with group = Together (group, node.group) }
        else
          let left, right = children node in
          if key < node.key then balance (insert key group left) node.key node.group right
          else balance left node.key node.group (insert key group right)

  let rec split after = function
    | Empty -> Empty, Empty
    | Node node ->
        let left, right = children node in
        if node.key <= after then
          let low, high = split after right in
          join left node.key node.group low, high
        else
          let low, high = split after left in
          low, join high node.key node.group right

  let rec take_min node =
    let left, right = children node in
    match left with
    | Empty -> node.key, node.group, right
    | Node left ->
        let key, group, rest = take_min left in
        key, group, balance rest node.key node.group right

  let rec fold f displacement tree acc =
    match tree with
    | Empty -> acc
    | Node node ->
        let child_displacement = displacement + node.displacement in
        let acc = fold f child_displacement node.left acc in
        let acc = f (node.key + displacement) node.group acc in
        fold f child_displacement node.right acc

  let rewrite tree after units =
    let before, rest = split after tree in
    let crossing, suffix = split (after + units) rest in
    (* Only the [units] distinct integer keys in (after, after + units]
       can cross or merge with the unchanged prefix. The parser deletes
       at least [units] UTF-16 units on this rewrite. *)
    let before = fold (fun key group tree -> insert (key - units) group tree)
        0 crossing before in
    match move (-units) suffix with
    | Empty -> before
    | Node suffix ->
        let key, group, rest = take_min suffix in
        join before key group rest

  let add tree pos = insert pos.first (Occurrence pos) tree

  let resolve tree =
    let rec apply key pending = function
      | Occurrence pos ->
          pos.last <- pos.last + (key - pos.first);
          pos.first <- key;
          (match pending with [] -> () | next :: rest -> apply key rest next)
      | Together (first, second) -> apply key (second :: pending) first
    in
    fold (fun key group () -> apply key [] group) 0 tree ()
end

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
let is_marker unit = unit = 0x24 || unit = 0x23

let first_opener line =
  let rec scan i =
    if i + 1 >= Array.length line then None
    else if is_marker line.(i) && line.(i + 1) = 0x7b then Some i
    else scan (i + 1)
  in
  scan 0

let rec scan_while text predicate i =
  if i < Array.length text && predicate text.(i)
  then scan_while text predicate (i + 1)
  else i

(* A line rewrite only deletes units. Keep the surviving units linked by their
   original indices so exposing an outer placeholder needs no line copy. The
   index past the end is the sentinel for both ends of the list. *)
type linked_line = { units : text; next : int array; previous : int array; sentinel : int }

let link_line units =
  let sentinel = Array.length units in
  { units; sentinel;
    next = Array.init (sentinel + 1) (fun i -> if i = sentinel then 0 else i + 1);
    previous = Array.init (sentinel + 1) (fun i -> if i = 0 then sentinel else i - 1) }

let unit_at line i unit = i <> line.sentinel && line.units.(i) = unit

let unit_reader line start =
  let cursor = ref start in
  fun _ ->
    let unit = line.units.(!cursor) in
    cursor := line.next.(!cursor);
    unit

let ordinal line start length =
  (* JS coerces the decimal digits to a double, including rounding and overflow. *)
  let read = unit_reader line start in
  let digits = String.init length (fun i -> Char.chr (read i)) in
  let number = float_of_string digits in
  Some (if number = 0. then 1e9 else number)

type placeholder = {
  close : int;
  seq : float option;
  name_start : int;
  name_length : int;
  prefix_length : int;
}

type numeric_prefix = Digits | Default of { digits : int; colon : int } | Named
type checkpoint = { at : int; consumed : int; numeric : numeric_prefix }
type opener = { marker : int; offset : int }
type waiter = {
  parent : opener;
  before_blocker : int;
  consumed_prefix : int;
  numeric_prefix : numeric_prefix;
  sensitive_tail : checkpoint list;
}

type search = Find of int * int | Resume of waiter

let find_placeholder line search waiters =
  let rec find i offset =
    if i = line.sentinel then None
    else
      let next = line.next.(i) in
      if is_marker line.units.(i) && unit_at line next 0x7b then
        scan { marker = i; offset } [] (line.next.(next)) 0 Digits [] None
      else find next (offset + 1)
  and scan opener waiters i consumed numeric sensitive fallback =
    let body () = line.next.(line.next.(opener.marker)) in
    let capture close seq name_start name_length prefix_length =
      Some (opener, waiters, { close; seq; name_start; name_length; prefix_length })
    in
    let capture_named close length = capture close None (body ()) length 2 in
    let capture_default close length digits colon =
      capture close (ordinal line (body ()) digits) line.next.(colon)
        (length - digits - 1) (3 + digits)
    in
    if i = line.sentinel then
      match fallback with
      | Some (close, length) -> capture_named close length
      | None -> None
    else
      let unit = line.units.(i) and next = line.next.(i) in
      match unit with
      | 0x7d ->
          (match numeric with
           | Digits when consumed > 0 ->
               capture i (ordinal line (body ()) consumed) i 0 (2 + consumed)
           | Default { digits; colon } -> capture_default i consumed digits colon
           | Digits | Named -> capture_named i consumed)
      | 0x7b ->
          (* The first unescaped brace has no opener. Edits later on this
             line cannot remove it or re-enable any of these waiters. *)
          (match fallback with
           | Some (close, length) -> capture_named close length
           | None -> find next (opener.offset + 3 + consumed))
      | 0x5c when next <> line.sentinel && is_brace line.units.(next) ->
          (match numeric with
           | Default { digits; colon } when unit_at line next 0x7d ->
               capture_default next (consumed + 1) digits colon
           | Digits | Default _ | Named ->
               let fallback =
                 if unit_at line next 0x7d then Some (next, consumed + 1) else fallback
               in
               scan opener waiters line.next.(next) (consumed + 2) Named [] fallback)
      | unit when is_marker unit && unit_at line next 0x7b ->
          (match fallback with
           | Some (close, length) -> capture_named close length
           | None ->
               (* This candidate cannot match until the inner opener brace
                  disappears. Save the already scanned prefix while trying
                  that opener, so a growing malformed prefix is read once. *)
               let waiter =
                 { parent = opener; before_blocker = line.previous.(i);
                   consumed_prefix = consumed; numeric_prefix = numeric;
                   sensitive_tail = sensitive }
               in
               let inner = { marker = i; offset = opener.offset + 2 + consumed } in
               scan inner (waiter :: waiters) line.next.(next) 0 Digits [] None)
      | unit ->
          let sensitive =
            if is_marker unit || unit = 0x5c then { at = i; consumed; numeric } :: sensitive
            else []
          in
          let numeric =
            match numeric with
            | Digits when is_digit unit -> Digits
            | Digits when unit = 0x3a && consumed > 0 ->
                Default { digits = consumed; colon = i }
            | Digits | Named -> Named
            | Default _ -> numeric
          in
          scan opener waiters next (consumed + 1) numeric sensitive fallback
  in
  match search with
  | Find (i, offset) -> find i offset
  | Resume waiter ->
      (* The splice can form an opener or escape with the preceding unit.
         Rewind that unit if it can participate in either token. *)
      (match waiter.sensitive_tail with
       | [] ->
           scan waiter.parent waiters line.next.(waiter.before_blocker)
             waiter.consumed_prefix waiter.numeric_prefix [] None
       | { at; consumed; numeric } :: tail ->
           scan waiter.parent waiters at consumed numeric tail None)

module Ordinals = Map.Make (Float)

module Names = Map.Make (struct
  type t = text

  let compare a b =
    let length = Array.length a in
    let length_order = Int.compare length (Array.length b) in
    if length_order <> 0 then length_order
    else
      let rec loop i =
        if i = length then 0
        else
          let order = Int.compare a.(i) b.(i) in
          if order = 0 then loop (i + 1) else order
      in
      loop 0
end)

type fields = {
  mutable ordinals : field Ordinals.t;
  mutable names : field Names.t;
  mutable named_in_reverse : field list;
}

let get_field fields seq name =
  let create () =
    { ordinal = seq; index = 0 }
  in
  match seq with
  | Some ordinal ->
      (match Ordinals.find_opt ordinal fields.ordinals with
       | Some field -> field
       | None ->
           let field = create () in
           fields.ordinals <- Ordinals.add ordinal field fields.ordinals;
           if Array.length name > 0 then (
             (* A later unnumbered reference resolves to the last field with
                this name in visit order. *)
             let is_last =
               match Names.find_opt name fields.names with
               | None -> true
               | Some { ordinal = None; _ } -> false
               | Some { ordinal = Some existing; _ } -> existing < ordinal
             in
             if is_last then fields.names <- Names.add name field fields.names);
           field)
  | None ->
      let named = Array.length name > 0 in
      (match (if named then Names.find_opt name fields.names else None) with
       | Some field -> field
       | None ->
           let field = create () in
           fields.named_in_reverse <- field :: fields.named_in_reverse;
           if named then fields.names <- Names.add name field fields.names;
           field)

let finish_line line length positions =
  let text = Array.init length (unit_reader line line.next.(line.sentinel)) in
  let escape_thresholds = ref [] and escapes = ref 0 in
  let body = unescape_braces text (fun source_index ->
    escape_thresholds := (source_index + !escapes) :: !escape_thresholds;
    incr escapes) in
  (match !escape_thresholds with
   | [] -> ()
   | thresholds ->
       (* Each escape shifts fields strictly after its original source index.
          After i earlier shifts, that is equivalent to testing the initial
          position against source_index + i. *)
       let sorted = Array.of_list (List.rev thresholds) in
       let rec count_before pos low high =
         if low = high then low
         else
           let mid = low + (high - low) / 2 in
           if sorted.(mid) < pos then count_before pos (mid + 1) high
           else count_before pos low mid
       in
       List.iter (fun pos ->
         let count = count_before pos.first 0 !escapes in
         pos.first <- pos.first - count;
         pos.last <- pos.last - count) positions);
  { body; positions = List.rev positions }

let remove_placeholder line start placeholder =
  let join left right =
    line.next.(left) <- right;
    line.previous.(right) <- left
  in
  let before = line.previous.(start) and after = line.next.(placeholder.close) in
  if placeholder.name_length = 0 then join before after
  else (
    join before placeholder.name_start;
    join line.previous.(placeholder.close) after);
  before

let parse template =
  let fields = { ordinals = Ordinals.empty; names = Names.empty; named_in_reverse = [] } in
  let parse_placeholders text first_opener =
    let line = link_line text in
    let rec loop search waiters length last_start coordinates positions =
      match find_placeholder line search waiters with
      | None ->
          Option.iter Coordinates.resolve coordinates;
          finish_line line length positions
      | Some (opener, waiters, placeholder) ->
          let first = opener.offset in
          let raw_name = Array.init placeholder.name_length (unit_reader line placeholder.name_start) in
          let name = unescape_braces raw_name (fun _ -> ()) in
          let stop = get_field fields placeholder.seq name in
          let shift = if placeholder.name_length = 0 then 2 else placeholder.prefix_length in
          let pos = { stop; first; last = first + Array.length name } in
          let coordinates =
            match coordinates with
            | None when first >= last_start -> None
            | previous ->
                let tree =
                  match previous with
                  | Some tree -> tree
                  | None -> List.fold_left Coordinates.add Coordinates.Empty positions
                in
                Some (Coordinates.add (Coordinates.rewrite tree first shift) pos)
          in
          let before = remove_placeholder line opener.marker placeholder in
          let search, waiters =
            match waiters with
            | waiter :: rest -> Resume waiter, rest
            | [] when before = line.sentinel -> Find (line.next.(line.sentinel), 0), []
            | [] -> Find (before, first - 1), []
          in
          loop search waiters (length - placeholder.prefix_length - 1)
            first coordinates (pos :: positions)
    in
    loop (Find (first_opener, first_opener)) [] (Array.length text) 0 None []
  in
  let parse_line text =
    match first_opener text with
    | None -> { body = unescape_braces text (fun _ -> ()); positions = [] }
    | Some first -> parse_placeholders text first
  in
  let lines = List.map parse_line (split_lines template) in
  let index = ref 0 in
  let assign field = field.index <- !index; incr index in
  Ordinals.iter (fun _ field -> assign field) fields.ordinals;
  List.iter assign (List.rev fields.named_in_reverse);
  lines

let is_whitespace = function
  | 0x09 | 0x0a | 0x0b | 0x0c | 0x0d | 0x20 | 0xa0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff -> true
  | unit -> unit >= 0x2000 && unit <= 0x200a

let instantiate template ~at ~line_text ~indent_unit =
  let base_indent =
    match template with
    | _ :: _ :: _ -> scan_while line_text is_whitespace 0
    | _ -> 0
  in
  let indent_unit_length = Array.length indent_unit in
  let rec collect pos first lines ranges = function
    | [] -> { lines = List.rev lines; ranges = List.rev ranges }
    | { body; positions } :: rest ->
        let line, offset =
          if first then Array.copy body, pos
          else
            let tabs = scan_while body (fun unit -> unit = 0x09) 0 in
            let indent = base_indent + (tabs * indent_unit_length) in
            let shift = indent - tabs in
            let line = Array.init (Array.length body + shift) (fun index ->
              if index < base_indent then line_text.(index)
              else if index < indent then indent_unit.((index - base_indent) mod indent_unit_length)
              else body.(index - shift))
            in
            line, pos + shift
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
  let rec keep_until limit mapped suffix =
    if suffix == limit then mapped
    else
      match suffix with
      | [] -> mapped
      | range :: rest -> keep_until limit (range :: mapped) rest
  in
  let rec loop mapped unchanged = function
    | [] ->
        (match mapped with
         | [] -> Some active
         | _ -> Some { active with instance_ranges = List.rev_append mapped unchanged })
    | range :: rest as remaining ->
        let from = map range.from ~assoc:Before ~mode:Track_del in
        let to_ = map range.to_ ~assoc:After ~mode:Track_del in
        match from, to_ with
        | Some from, Some to_ when from = range.from && to_ = range.to_ ->
            loop mapped unchanged rest
        | Some from, Some to_ ->
            let mapped = keep_until remaining mapped unchanged in
            loop ({ range with from; to_ } :: mapped) rest rest
        | None, _ | _, None -> None
  in
  loop [] active.instance_ranges active.instance_ranges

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
  let bounds range = min range.anchor range.head, max range.anchor range.head in
  match selection with
  | [] -> true
  | [ range ] ->
      let from, to_ = bounds range in
      List.exists (fun field ->
        field.field = active.current && field.from <= from && field.to_ >= to_)
        active.instance_ranges
  | _ ->
      let fields =
        List.filter (fun field -> field.field = active.current) active.instance_ranges
        |> List.sort (fun a b -> Int.compare a.from b.from)
      in
      let selection =
        List.map bounds selection |> List.sort (fun (a, _) (b, _) -> Int.compare a b)
      in
      (* The greatest end among fields that start before a selection gives
         its exact containment result, even when field ranges overlap. *)
      let rec contains fields furthest = function
        | [] -> true
        | (from, to_) :: rest as pending ->
            (match fields with
             | field :: fields when field.from <= from ->
                 let furthest =
                   match furthest with
                   | Some right when right >= field.to_ -> furthest
                   | _ -> Some field.to_
                 in
                 contains fields furthest pending
             | _ ->
                 match furthest with
                 | Some right when right >= to_ -> contains fields furthest rest
                 | _ -> false)
      in
      contains fields None selection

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

module State = Codemirror_ml_state
module Editor_state = State.Editor_state
module Transaction = State.Transaction
module Effect = State.State_effect
module Selection = State.Editor_selection
module Range = State.Selection_range
module View = Codemirror_ml_view
module Editor_view = View.Editor_view
module Decoration = View.Decoration
module Keymap = View.Keymap
module Indent = Codemirror_ml_language.Indent

let position_mapper changes =
  let ranges =
    lazy
      (let edits = ref [] in
       State.Change_desc.iter_changed_ranges changes ~individual:true
         (fun from_a to_a from_b _ -> edits := (from_a, to_a, from_b) :: !edits);
       Array.of_list (List.rev !edits))
  in
  fun pos ~assoc ~mode:Track_del ->
    let ranges = Lazy.force ranges in
    let count = Array.length ranges in
    (* Seek the first edit that can own this position. At the left side of an
       insertion, a before-associated endpoint stays before the inserted text. *)
    let rec seek low high =
      if low = high then low
      else
        let mid = (low + high) / 2 in
        let from_a, to_a, _ = ranges.(mid) in
        if to_a < pos || (to_a = pos && (assoc = After || from_a <> to_a)) then
          seek (mid + 1) high
        else seek low mid
    in
    let i = seek 0 count in
    if i = count then
      Some
        (pos
        + State.Change_desc.new_length changes
        - State.Change_desc.length changes)
    else
      let from_a, _, from_b = ranges.(i) in
      if pos <= from_a then Some (pos + from_b - from_a) else None

let set_active =
  Effect.define
    ~map:(fun value changes ->
      Some (map_effect (position_mapper changes) value))
    ()

module Field_marker = Decoration.Widget.Make (Unit) ()

let field_position_class = "cm-snippetFieldPosition"

let field_marker =
  Decoration.widget
    (Field_marker.create ~attributes:[ ("class", field_position_class) ] ())

let field_mark = Decoration.mark ~class_name:"cm-snippetField" ()

let decorate active =
  List.map
    (fun { from; to_; _ } ->
      let decoration = if from = to_ then field_marker else field_mark in
      Decoration.range decoration ~from ~to_)
    (active_ranges active)
  |> Decoration.set

let snippet_state =
  State.State_field.define
    ~create:(fun _ -> None)
    ~update:(fun current tr ->
      let effects =
        List.filter_map (Effect.get set_active) (Transaction.effects tr)
      in
      let changes =
        if Transaction.doc_changed tr then
          Some
            (position_mapper (State.Change_set.desc (Transaction.changes tr)))
        else None
      in
      let selection =
        Option.map
          (fun sel ->
            List.map
              (fun range ->
                { anchor = Range.anchor range; head = Range.head range })
              (Selection.ranges sel))
          (Transaction.selection tr)
      in
      match update (Option.map fst current) ~effects ~changes ~selection with
      | None -> None
      | Some active -> (
          match current with
          | Some (previous, _) when previous == active -> current
          | Some (previous, deco)
            when active_ranges previous == active_ranges active ->
              Some (active, deco)
          | _ -> Some (active, decorate active)))
    ~provide:(fun field ->
      State.Facet.from_map Editor_view.decorations field (fun active ->
          Editor_view.Static
            (Option.fold ~none:Decoration.none ~some:snd active)))
    ()

let active_snippet state =
  Option.bind (Editor_state.field_opt state snippet_state) (Option.map fst)

let editor_selection =
  Option.map (fun ranges ->
      Selection.create
        (List.map (fun { anchor; head } -> Range.range ~anchor head) ranges))

let snippet_effects = function
  | None -> []
  | Some value -> [ Effect.of_ set_active value ]

let dispatch_action state dispatch = function
  | None -> false
  | Some { selection; snippet_effect; scroll_into_view } ->
      dispatch
        (Editor_state.update state
           [
             Transaction.spec
               ?selection:(editor_selection selection)
               ~effects:(snippet_effects snippet_effect)
               ~scroll_into_view ();
           ]);
      true

let run action ~state ~dispatch =
  dispatch_action state dispatch (action (active_snippet state))

let next_snippet_field = run next_field
let prev_snippet_field = run prev_field
let clear_snippet = run clear
let has_next_snippet_field state = has_next_field (active_snippet state)
let has_prev_snippet_field state = has_prev_field (active_snippet state)

let default_snippet_keymap =
  let shortcut key = Result.get_ok (Keymap.parse_shortcut key) in
  [
    Keymap.state_binding ~key:(shortcut "Tab")
      ~run:(Keymap.state_command next_snippet_field)
      ~shift:(Keymap.state_command prev_snippet_field)
      ();
    Keymap.state_binding ~key:(shortcut "Escape")
      ~run:(Keymap.state_command clear_snippet)
      ();
  ]

let snippet_keymap =
  State.Facet.define
    ~combine:(function
      | bindings :: _ -> bindings | [] -> default_snippet_keymap)
    ()

let select_by_pointer view event =
  let state = Editor_view.state view in
  match
    ( active_snippet state,
      View.View_event.get View.View_event.pointer_down event )
  with
  | (Some _ as active), Some { x; y; _ } ->
      let pos = Editor_view.pos_at_coords view { x; y } in
      dispatch_action state
        (fun tr -> ignore (Editor_view.dispatch view tr))
        (pointer_select active pos)
  | _ -> false

let snippet_extension =
  State.Extension.group
    [
      State.State_field.extension snippet_state;
      State.Precedence.highest
        (State.Facet.compute Keymap.keymap
           [ State.Facet.dependency snippet_keymap ]
           (fun state -> Editor_state.facet state snippet_keymap));
      Editor_view.event_handlers [ ("pointerdown", select_by_pointer) ];
    ]

(* Only read the indentation, including when the insertion line is a large,
   fragmented rope line. *)
let line_indent doc at =
  let ({ from; to_; _ } : State.Text.line_bounds) =
    State.Text.line_bounds_at doc at
  in
  let rec scan pos reversed =
    if pos >= to_ then Array.of_list (List.rev reversed)
    else
      let start, chunk = State.Text.chunk_at doc pos in
      let limit = min to_ (start + State.Utf16.length chunk) in
      let rec in_chunk pos reversed =
        if pos >= limit then scan pos reversed
        else
          let unit = State.Utf16.get chunk (pos - start) in
          if is_whitespace unit then in_chunk (pos + 1) (unit :: reversed)
          else Array.of_list (List.rev reversed)
      in
      in_chunk pos reversed
  in
  scan from []

let apply_template ?picked_completion template ~state ~completion ~from ~to_ =
  let line_text, indent_unit =
    match template with
    | _ :: _ :: _ ->
        ( line_indent (Editor_state.doc state) from,
          State.Utf16.to_code_units
            (Indent.state_indent_string state
               ~columns:(Indent.get_state_indent_unit state)) )
    | _ -> ([||], [||])
  in
  let main = Selection.main (Editor_state.selection state) in
  let { replacement; dispatch; install_snippet; picked_completion = completion }
      =
    start template ~at:from ~to_ ~line_text ~indent_unit
      ~main:{ anchor = Range.anchor main; head = Range.head main }
      ~installed:(Option.is_some (Editor_state.field_opt state snippet_state))
      ~completion
  in
  let annotations =
    match (completion, picked_completion) with
    | Some value, Some key -> [ State.Annotation.of_ key value ]
    | _ -> []
  in
  let user_event = Option.map (fun _ -> "input.complete") completion in
  let effects = snippet_effects dispatch.snippet_effect in
  let effects =
    if install_snippet then
      effects @ [ Effect.of_ Effect.append_config snippet_extension ]
    else effects
  in
  let inserted =
    State.Text.of_lines (List.map State.Utf16.of_code_units replacement.insert)
  in
  let changes =
    State.Change_set.Edit
      {
        from = replacement.replace_from;
        to_ = Some replacement.replace_to;
        insert = Some (Text inserted);
      }
  in
  Editor_state.update state
    [
      Transaction.spec ~changes
        ?selection:(editor_selection dispatch.selection)
        ~effects ~annotations ?user_event
        ~scroll_into_view:dispatch.scroll_into_view ();
    ]

let snippet ?picked_completion template =
  let template = parse template in
  fun view completion ~from ~to_ ->
    let state = Editor_view.state view in
    let tr =
      apply_template ?picked_completion template ~state ~completion ~from ~to_
    in
    ignore (Editor_view.dispatch view tr)

let snippet_completion ~picked_completion template completion =
  let apply = snippet ~picked_completion template in
  {
    completion with
    Completion.apply =
      Custom (fun view picked ~from ~to_ -> apply view (Some picked) ~from ~to_);
  }
