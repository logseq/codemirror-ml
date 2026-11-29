(* Ported from @codemirror/lang-markdown src/commands.ts and the keymap in
   src/index.ts at 7c1d1986d689b603d4e65e2b578a008321e764b4.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_state
open Codemirror_ml_language
module Tree = Lezer_common.Tree
module Node = Tree.Syntax_node
module Keymap = Codemirror_ml_view.Keymap

type list_kind = Ordered | Bullet

type context = {
  node : Node.t;
  item : (list_kind * Node.t) option;
  from : int;
  to_ : int;
  leading_spaces : int;
  marker : string;
  trailing_spaces : int;
}

let spaces count = String.make (max 0 count) ' '
let is_digit code = code >= 0x30 && code <= 0x39
let is_space code = code = 0x20

(* Match the ECMAScript whitespace and line terminators recognized by \s. *)
let is_whitespace = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      true
  | code -> code >= 0x2000 && code <= 0x200a

let is_quote_space code = code = 0x3e || is_whitespace code

let code_at text pos =
  if pos < Utf16.length text then Utf16.get text pos else -1

let scan_until text limit start predicate =
  let limit = min limit (Utf16.length text) in
  let rec loop pos =
    if pos < limit && predicate (Utf16.get text pos) then loop (pos + 1)
    else pos
  in
  loop start

let scan text start = scan_until text (Utf16.length text) start

let only text from to_ predicate =
  let to_ = min to_ (Utf16.length text) in
  scan_until text to_ from predicate >= to_

let edit ?insert from to_ =
  Change_set.Edit
    {
      from;
      to_ = Some to_;
      insert = Option.map (fun text -> Change_set.String text) insert;
    }

let insert_ascii str = Utf16.of_utf8 str

let item_number item doc =
  let from = Node.from item in
  let text =
    Text.slice_string doc ~from ~to_:(min (from + 10) (Text.length doc)) ()
  in
  let digits = scan text 0 is_whitespace in
  let end_ = scan text digits is_digit in
  let rec read pos value =
    if pos = end_ then value
    else read (pos + 1) ((value * 10) + Utf16.get text pos - 0x30)
  in
  (digits, end_, read digits 0)

let marker context doc add =
  let number =
    match context.item with
    | Some (Ordered, item) ->
        let _, _, number = item_number item doc in
        string_of_int (number + add)
    | _ -> ""
  in
  spaces context.leading_spaces
  ^ number ^ context.marker
  ^ spaces context.trailing_spaces

let blank ?width ?(trailing = true) context =
  let quoting = context.marker = ">" in
  let min_width = if quoting then 1 else context.leading_spaces in
  let requested =
    match width with
    | Some width -> width
    | None ->
        context.to_ - context.from
        - if trailing then 0 else context.trailing_spaces
  in
  let width = max requested min_width in
  if quoting then ">" ^ spaces (width - 1) else spaces width

let task_marker text from =
  let bracket = scan text from is_space in
  if
    bracket - from >= 1
    && bracket - from <= 4
    && code_at text bracket = 0x5b
    && (match code_at text (bracket + 1) with
      | 0x20 | 0x78 | 0x58 -> true
      | _ -> false)
    && code_at text (bracket + 2) = 0x5d
    && code_at text (bracket + 3) = 0x20
  then (spaces (bracket - from) ^ "[ ]", bracket + 3)
  else ("", from)

let list_context item node text from =
  let start = scan text from is_space in
  let make kind mark after =
    let end_ = scan text after is_space in
    let trailing = end_ - after in
    if kind = Bullet && trailing = 0 then None
    else
      let trailing_spaces =
        if trailing > 4 || (kind = Ordered && trailing = 4) then trailing - 4
        else trailing
      in
      Some
        {
          node;
          item = Some (kind, item);
          from;
          to_ = after + trailing_spaces;
          leading_spaces = start - from;
          marker = mark;
          trailing_spaces;
        }
  in
  match Node.name node with
  | "OrderedList" -> (
      let punct = scan text start is_digit in
      match code_at text punct with
      | (0x2e | 0x29) as code when punct > start ->
          make Ordered (String.make 1 (Stdlib.Char.chr code)) (punct + 1)
      | _ -> None)
  | "BulletList" -> (
      match code_at text start with
      | (0x2d | 0x2b | 0x2a) as code ->
          let task, after = task_marker text (start + 1) in
          make Bullet (String.make 1 (Stdlib.Char.chr code) ^ task) after
      | _ -> None)
  | _ -> None

let context_at node doc =
  (* Keep marker columns relative to the lines where they originated. They
     still define the indentation for lazy continuation on a later line. *)
  let rec ancestors acc = function
    | None -> List.filter_map resolve acc
    | Some node -> (
        match Node.name node with
        | "FencedCode" -> []
        | "ListItem" | "Blockquote" ->
            ancestors (node :: acc) (Node.parent node)
        | _ -> ancestors acc (Node.parent node))
  and resolve node =
    let line = Text.line_at doc (Node.from node) in
    let from = Node.from node - line.from in
    if Node.name node = "Blockquote" then
      let mark = scan line.text from is_space in
      if code_at line.text mark <> 0x3e then None
      else
        let trailing_spaces =
          if code_at line.text (mark + 1) = 0x20 then 1 else 0
        in
        Some
          {
            node;
            item = None;
            from;
            to_ = mark + 1 + trailing_spaces;
            leading_spaces = 0;
            marker = ">";
            trailing_spaces;
          }
    else
      Option.bind (Node.parent node) (fun parent ->
          list_context node parent line.text from)
  in
  ancestors [] (Some node)

let second_item node =
  let rec find seen = function
    | None -> None
    | Some sibling ->
        if Node.name sibling = "ListItem" then
          if seen then Some sibling else find true (Node.next_sibling sibling)
        else find seen (Node.next_sibling sibling)
  in
  find false (Node.first_child node)

let renumber_list ?(offset = 0) item doc tail =
  let rec loop previous edits = function
    | None -> List.rev_append edits tail
    | Some node -> (
        if Node.name node <> "ListItem" then
          loop previous edits (Node.next_sibling node)
        else
          let digits, end_, number = item_number node doc in
          let next = Node.next_sibling node in
          match previous with
          | None -> loop (Some number) edits next
          | Some prev when number = prev + 1 ->
              let from = Node.from node in
              let insert = insert_ascii (string_of_int (prev + 2 + offset)) in
              loop (Some number)
                (edit ~insert (from + digits) (from + end_) :: edits)
                next
          | Some _ -> List.rev_append edits tail)
  in
  loop None [] (Some item)

let renumber_context ?offset context doc edits =
  match context.item with
  | Some (Ordered, item) -> renumber_list ?offset item doc edits
  | _ -> edits

(* Markdown uses four-column tabs independently of the editor's tab size. *)
let column text to_ = Column.count_column ~to_ ~tab_size:4 text
let tab = Utf16.of_utf8 "\t"

let normalize_indent content state =
  let rec skip pos =
    if
      pos < String.length content
      && (content.[pos] = ' ' || content.[pos] = '\t')
    then skip (pos + 1)
    else pos
  in
  let blank = skip 0 in
  let unit = Editor_state.facet state Indent.indent_unit in
  if
    blank = 0
    || Indent.get_indent_unit ~tab_size:1 unit <> 1
    || not (Utf16.equal (Indent.indent_string ~tab_size:1 unit ~columns:1) tab)
  then content
  else
    let col = column (insert_ascii content) blank in
    String.make (col / 4) '\t'
    ^ spaces (col mod 4)
    ^ String.sub content blank (String.length content - blank)

let blank_prefix text buffer context next =
  let width = column text next.from - Buffer.length buffer in
  Buffer.add_string buffer (blank ~width context)

let blank_line context state (line : Text.line) =
  let buffer = Buffer.create 16 in
  let rec loop = function
    | context :: (next :: _ as rest) ->
        blank_prefix line.text buffer context next;
        loop rest
    | [ context ] -> Buffer.add_string buffer (blank ~trailing:false context)
    | [] -> ()
  in
  loop context;
  normalize_indent (Buffer.contents buffer) state

let non_tight_list context doc =
  Option.is_some context.item
  &&
  match (Node.first_child context.node, second_item context.node) with
  | Some first, Some second ->
      let line1 = Text.line_at doc (Node.to_ first) in
      let line2 = Text.line_bounds_at doc (Node.from second) in
      let empty = only line1.text 0 (Utf16.length line1.text) is_quote_space in
      (line1.number + if empty then 0 else 1) < line2.number
  | _ -> false

let range_change range changes : Editor_state.range_change =
  { range; changes; effects = [] }

let cursor_change pos edits =
  range_change (Selection_range.cursor pos) (Some (Change_set.Specs edits))

let run_changes ~user_event state dispatch change_range =
  let declined = ref false in
  let changes =
    Editor_state.change_by_range state (fun range ->
        match change_range range with
        | Some change -> change
        | None ->
            declined := true;
            range_change range None)
  in
  if !declined then false
  else (
    dispatch
      (Editor_state.update state
         [ changes; Transaction.spec ~scroll_into_view:true ~user_event () ]);
    true)

let is_blank_after text from = only text from (Utf16.length text) is_whitespace

let empty_list_item ~non_tight_lists state (line : Text.line) pos outer inner
    item =
  let doc = Editor_state.doc state in
  if
    Node.from item < line.from
    && not (only line.text 0 inner.to_ is_quote_space)
  then None
  else
    let exit_list =
      Option.exists
        (fun first -> Node.to_ first >= pos)
        (Node.first_child inner.node)
      || Option.exists
           (fun second -> Node.to_ second < pos)
           (second_item inner.node)
      || (line.from > 0
         &&
         let previous = Text.line_at doc (line.from - 1) in
         only previous.text 0 (Utf16.length previous.text) is_quote_space)
      || not non_tight_lists
    in
    if exit_list then
      let next = match outer with [] -> None | next :: _ -> Some next in
      let del_to, insert =
        match next with
        | Some context when Option.is_some context.item ->
            (line.from + context.from, marker context doc 1)
        | Some context -> (line.from + context.to_, "")
        | None -> (line.from, "")
      in
      let renew_outer =
        match next with
        | None -> []
        | Some context -> renumber_context context doc []
      in
      let renumber = renumber_context ~offset:(-2) inner doc renew_outer in
      let change = edit ~insert:(insert_ascii insert) del_to pos in
      Some (cursor_change (del_to + String.length insert) (change :: renumber))
    else
      let insert = blank_line (List.rev outer) state line in
      let changes =
        Utf16.append (insert_ascii insert) (Editor_state.line_break state)
      in
      Some
        (cursor_change
           (pos + String.length insert + 1)
           [ edit ~insert:changes line.from line.from ])

let end_quote state (line : Text.line) inner range =
  if line.from = 0 then None
  else
    let previous = Text.line_at (Editor_state.doc state) (line.from - 1) in
    if
      code_at previous.text inner.from = 0x3e
      && is_blank_after previous.text (inner.from + 1)
    then
      let changes =
        Editor_state.changes state
          (Change_set.Specs
             [
               edit (previous.from + inner.from) previous.to_;
               edit (line.from + inner.from) line.to_;
             ])
      in
      Some
        (range_change
           (Selection_range.map range (Change_set.desc changes))
           (Some (Change_set.Set changes)))
    else None

let markup_prefix code =
  is_whitespace code || is_digit code
  ||
  match code with
  | 0x2e | 0x29 | 0x2d | 0x2b | 0x2a | 0x3e -> true
  | _ -> false

let continue_line state (line : Text.line) pos outer inner =
  let doc = Editor_state.doc state in
  let continued =
    Option.exists (fun (_, item) -> Node.from item < line.from) inner.item
  in
  let buffer = Buffer.create 16 in
  let rec loop = function
    | context :: (next :: _ as rest) ->
        blank_prefix line.text buffer context next;
        loop rest
    | [ last ] ->
        Buffer.add_string buffer
          (if continued then blank last else marker last doc 1)
    | [] -> ()
  in
  if (not continued) || scan line.text 0 markup_prefix >= inner.to_ then
    loop (List.rev (inner :: outer));
  let rec trim i =
    if i > 0 && is_whitespace (Utf16.get line.text (i - 1)) then trim (i - 1)
    else i
  in
  let from = line.from + trim (pos - line.from) in
  let newline = Editor_state.line_break state in
  let indent = insert_ascii (normalize_indent (Buffer.contents buffer) state) in
  let insert =
    if non_tight_list inner doc then
      Utf16.concat
        [
          insert_ascii (blank_line (List.rev outer) state line); newline; indent;
        ]
    else indent
  in
  let changes = edit ~insert:(Utf16.append newline insert) from pos in
  let edits = renumber_context inner doc [ changes ] in
  Some (cursor_change (from + Utf16.length insert + 1) edits)

let insert_newline_continue_markup_command ~language ?(non_tight_lists = true)
    () ~state ~dispatch =
  let doc = Editor_state.doc state in
  let tree = Language.syntax_tree state in
  run_changes ~user_event:"input" state dispatch (fun range ->
      let pos = Selection_range.from range in
      if
        (not (Selection_range.is_empty range))
        || not
             (Language.is_active_at ~side:Before language state pos
             || Language.is_active_at ~side:After language state pos)
      then None
      else
        let line = Text.line_at doc pos in
        let col = pos - line.from in
        let context = context_at (Tree.resolve_inner ~side:Left tree pos) doc in
        let rec trim = function
          | inner :: outer when inner.from > col -> trim outer
          | rest -> rest
        in
        match trim (List.rev context) with
        | [] -> None
        | inner :: outer ->
            if inner.to_ - inner.trailing_spaces > col then None
            else if is_blank_after line.text inner.to_ then
              match inner.item with
              | Some (_, item) ->
                  empty_list_item ~non_tight_lists state line pos outer inner
                    item
              | None -> (
                  match end_quote state line inner range with
                  | Some _ as result -> result
                  | None -> continue_line state line pos outer inner)
            else continue_line state line pos outer inner)

let insert_newline_continue_markup ~language =
  insert_newline_continue_markup_command ~language ()

let is_mark node =
  match Node.name node with "QuoteMark" | "ListMark" -> true | _ -> false

let context_node_for_delete tree pos =
  let node = Tree.resolve_inner ~side:Left tree pos in
  let rec scan node pos =
    match Node.child_before node pos with
    | Some prev when is_mark prev -> scan node (Node.from prev)
    | Some prev
      when Node.name prev = "OrderedList" || Node.name prev = "BulletList" -> (
        match Node.last_child prev with
        | Some last -> scan last (Node.to_ last)
        | None -> node)
    | _ -> node
  in
  if is_mark node then
    match Node.parent node with
    | Some parent -> scan parent (Node.from node)
    | None -> node
  else scan node pos

let delete_markup_backward ~language ~state ~dispatch =
  let doc = Editor_state.doc state in
  let tree = Language.syntax_tree state in
  run_changes ~user_event:"delete" state dispatch (fun range ->
      let pos = Selection_range.from range in
      if
        (not (Selection_range.is_empty range))
        || not (Language.is_active_at language state pos)
      then None
      else
        let line = Text.line_at doc pos in
        let col = pos - line.from in
        match List.rev (context_at (context_node_for_delete tree pos) doc) with
        | [] -> None
        | inner :: _ ->
            let space_end =
              inner.to_ - inner.trailing_spaces
              + if inner.trailing_spaces > 0 then 1 else 0
            in
            if col > space_end && only line.text space_end col is_whitespace
            then
              let start = line.from + space_end in
              Some (cursor_change start [ edit start pos ])
            else if
              col = space_end
              && (Option.exists
                    (fun (_, item) -> line.from <= Node.from item)
                    inner.item
                 || only line.text 0 inner.to_ is_quote_space)
            then
              let start = line.from + inner.from in
              match inner.item with
              | Some (_, item)
                when Node.from inner.node < Node.from item
                     && not (only line.text inner.from inner.to_ is_whitespace)
                ->
                  let width =
                    column line.text inner.to_ - column line.text inner.from
                  in
                  let insert = blank ~width inner in
                  let insert =
                    if start = line.from then normalize_indent insert state
                    else insert
                  in
                  Some
                    (cursor_change
                       (start + String.length insert)
                       [
                         edit ~insert:(insert_ascii insert) start
                           (line.from + inner.to_);
                       ])
              | _ when start < pos ->
                  Some (cursor_change start [ edit start pos ])
              | _ -> None
            else None)

let markdown_keymap ~language =
  let binding key run =
    let key = Keymap.shortcut (Keymap.stroke (Keymap.key_of_name key)) [] in
    Keymap.state_binding ~key ~run:(Keymap.state_command run) ()
  in
  [
    binding "Enter" (insert_newline_continue_markup ~language);
    binding "Backspace" (delete_markup_backward ~language);
  ]
