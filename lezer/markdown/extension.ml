(* Ported from @lezer/markdown 1.8.2 src/extension.ts.
   Copyright (C) 2020 by Marijn Haverbeke and others. MIT license. *)

open Markdown
module Text = Lezer_common.Input.Text
module Regexp = Codemirror_regexp
module Tags = Codemirror_ml_lezer_highlight.Highlight.Tags

let regexp_text text = Regexp.Utf16.init (Text.length text) (Text.get text)

let regexp ?flags pattern =
  let source = regexp_text (Text.of_utf8 pattern) in
  match Regexp.compile ?flags source with
  | Ok regexp -> regexp
  | Error _ -> invalid_arg ("Markdown extension regular expression: " ^ pattern)

let exec regexp text = fst (Regexp.exec regexp text)
let test regexp text = Option.is_some (exec regexp text)

let ascii_word ch =
  (ch >= 0x30 && ch <= 0x39)
  || (ch >= 0x41 && ch <= 0x5a)
  || ch = 0x5f
  || (ch >= 0x61 && ch <= 0x7a)

(* The ECMAScript \s character class. *)
let js_whitespace = function
  | 0x20 | 0xa0 | 0x1680 | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff
    ->
      true
  | ch -> (ch >= 0x9 && ch <= 0xd) || (ch >= 0x2000 && ch <= 0x200a)

let strikethrough_delim =
  Delimiter_type.create ~resolve:"Strikethrough" ~mark:"StrikethroughMark" ()

let parse_strikethrough cx next pos =
  let open Inline_context in
  if next <> 126 || char cx (pos + 1) <> 126 || char cx (pos + 2) = 126 then -1
  else
    let before = slice cx ~from:(pos - 1) ~to_:pos in
    let after = slice cx ~from:(pos + 2) ~to_:(pos + 3) in
    let whitespace text =
      Text.length text = 0 || js_whitespace (Text.get text 0)
    in
    let s_before = whitespace before and s_after = whitespace after in
    let p_before = punctuation before and p_after = punctuation after in
    add_delimiter cx strikethrough_delim ~from:pos ~to_:(pos + 2)
      ~open_:((not s_after) && ((not p_after) || s_before || p_before))
      ~close:((not s_before) && ((not p_before) || s_after || p_after))

let strikethrough =
  config
    ~define_nodes:
      [
        node
          ~styles:[ ("Strikethrough/...", [ Tags.strikethrough ]) ]
          "Strikethrough";
        node ~style:[ Tags.processing_instruction ] "StrikethroughMark";
      ]
    ~parse_inline:
      [ inline_parser ~after:"Emphasis" "Strikethrough" parse_strikethrough ]
    ()

(* Count cells, and build their elements when an absolute offset is provided. *)
let parse_row ?offset cx text start =
  let length = Text.length text in
  let add_cell cell_start cell_end elts =
    match offset with
    | Some offset when cell_start >= 0 ->
        let from = offset + cell_start in
        let content = Text.slice text ~from:cell_start ~to_:cell_end in
        let children =
          parse_inline (Block_context.parser cx) content ~offset:from
        in
        Block_context.elt ~children cx "TableCell" from (offset + cell_end)
        :: elts
    | _ -> elts
  in
  let rec loop i count first cell_start cell_end escaped elts =
    if i >= length then
      let count = if cell_start >= 0 then count + 1 else count in
      (count, List.rev (add_cell cell_start cell_end elts))
    else
      let next = Text.get text i in
      if next = 124 && not escaped then
        let count =
          if (not first) || cell_start >= 0 then count + 1 else count
        in
        let elts =
          match offset with
          | None -> elts
          | Some offset ->
              Block_context.elt cx "TableDelimiter" (offset + i) (offset + i + 1)
              :: add_cell cell_start cell_end elts
        in
        loop (i + 1) count false (-1) (-1) false elts
      else
        let cell_start, cell_end =
          if escaped || (next <> 32 && next <> 9) then
            ((if cell_start < 0 then i else cell_start), i + 1)
          else (cell_start, cell_end)
        in
        loop (i + 1) count first cell_start cell_end
          ((not escaped) && next = 92)
          elts
  in
  loop start 0 true (-1) (-1) false []

let has_pipe text start =
  let length = Text.length text in
  let rec loop i =
    i < length
    &&
    match Text.get text i with
    | 124 -> true
    | 92 -> loop (i + 2)
    | _ -> loop (i + 1)
  in
  loop start

let delimiter_line = regexp {|^[>\s]*\|?(\s*:?-+:?\s*\|)+(\s*:?-+:?\s*)?$|}

type table_state = Awaiting_delimiter | Rejected | Rows of Element.t list

let table_parser () =
  let state = ref Awaiting_delimiter in
  let next_line cx line leaf =
    let text = Line.text line in
    let pos = Line.pos line in
    let offset = Block_context.line_start cx in
    (match !state with
    | Awaiting_delimiter ->
        state := Rejected;
        let next = Line.next line in
        if next = 45 || next = 58 || next = 124 then
          let line_text = Text.slice text ~from:pos ~to_:(Text.length text) in
          if test delimiter_line (regexp_text line_text) then
            let start = Leaf_block.start leaf in
            let content = Leaf_block.content leaf in
            let first_count, first_row = parse_row ~offset:start cx content 0 in
            if first_count = fst (parse_row cx line_text 0) then
              let header =
                Block_context.elt ~children:first_row cx "TableHeader" start
                  (start + Text.length content)
              in
              let delimiter =
                Block_context.elt cx "TableDelimiter" (offset + pos)
                  (offset + Text.length text)
              in
              state := Rows [ delimiter; header ]
    | Rejected -> ()
    | Rows rows ->
        let _, children = parse_row ~offset cx text pos in
        let row =
          Block_context.elt ~children cx "TableRow" (offset + pos)
            (offset + Text.length text)
        in
        state := Rows (row :: rows));
    false
  in
  let finish cx leaf =
    match !state with
    | Rows rows ->
        let start = Leaf_block.start leaf in
        let children = List.rev rows in
        Block_context.add_leaf_element cx leaf
          (Block_context.elt ~children cx "Table" start
             (start + Text.length (Leaf_block.content leaf)));
        true
    | Awaiting_delimiter | Rejected -> false
  in
  { next_line; finish }

let table_leaf _ leaf =
  if has_pipe (Leaf_block.content leaf) 0 then Some (table_parser ()) else None

let table =
  let end_leaf cx line leaf =
    let text = Line.text line and pos = Line.base_pos line in
    if Leaf_block.has_parser leaf table_leaf || not (has_pipe text pos) then
      false
    else
      let next = Block_context.peek_line cx in
      test delimiter_line (regexp_text next)
      && fst (parse_row cx text pos) = fst (parse_row cx next pos)
  in
  config
    ~define_nodes:
      [
        node ~block:true "Table";
        node ~styles:[ ("TableHeader/...", [ Tags.heading ]) ] "TableHeader";
        node "TableRow";
        node ~style:[ Tags.content ] "TableCell";
        node ~style:[ Tags.processing_instruction ] "TableDelimiter";
      ]
    ~parse_block:
      [
        block_parser ~before:"SetextHeading" ~leaf:table_leaf ~end_leaf "Table";
      ]
    ()

let task_list =
  let task_start text =
    Text.length text >= 4
    && Text.get text 0 = 91
    && (match Text.get text 1 with 32 | 120 | 88 -> true | _ -> false)
    && Text.get text 2 = 93
    && match Text.get text 3 with 32 | 9 -> true | _ -> false
  in
  let finish cx leaf =
    let start = Leaf_block.start leaf in
    let text = Leaf_block.content leaf in
    let stop = Text.length text in
    let content = Text.slice text ~from:3 ~to_:stop in
    let children =
      Block_context.elt cx "TaskMarker" start (start + 3)
      :: parse_inline (Block_context.parser cx) content ~offset:(start + 3)
    in
    Block_context.add_leaf_element cx leaf
      (Block_context.elt ~children cx "Task" start (start + stop));
    true
  in
  let leaf cx leaf =
    if
      task_start (Leaf_block.content leaf)
      && Block_context.parent_type cx None = "ListItem"
    then Some { next_line = (fun _ _ _ -> false); finish }
    else None
  in
  config
    ~define_nodes:
      [
        node ~block:true ~style:[ Tags.list ] "Task";
        node ~style:[ Tags.atom ] "TaskMarker";
      ]
    ~parse_block:[ block_parser ~after:"SetextHeading" ~leaf "TaskList" ]
    ()

let autolink_re =
  regexp ~flags:"gy" {|(www\.)|(https?://)|([\w.+-]{1,100}@)|(mailto:|xmpp:)|}

let url_re = regexp ~flags:"gy" {|[\w-]+(\.[\w-]+)+(:\d+)?(/[^\s<]*)?|}
let last_two_domain_words = regexp {|[\w-]+\.[\w-]+($|[/:])|}
let email_re = regexp ~flags:"gy" {|[\w.+-]+@[\w-]+(\.[\w.-]+)+|}
let xmpp_resource_re = regexp ~flags:"gy" {|/[a-zA-Z\d@.]+|}
let entity_at_end = regexp {|&(?:#\d+|#x[a-f\d]+|\w+);$|}
let no_bracket = regexp {|([^\[\]]|\[[^\]]*\])*|}
let exec_at re text pos = fst (Regexp.exec ~last_index:pos re text)

let count text from to_ ch =
  let rec loop i result =
    if i = to_ then result
    else loop (i + 1) (if Text.get text i = ch then result + 1 else result)
  in
  loop from 0

let autolink_url_end text input from =
  let rec trim stop =
    match Text.get text (stop - 1) with
    | 63 | 33 | 46 | 44 | 58 | 42 | 95 | 126 -> trim (stop - 1)
    | 41 when count text from stop 41 > count text from stop 40 ->
        trim (stop - 1)
    | 59 -> (
        match exec entity_at_end (Regexp.Utf16.sub input ~start:from ~stop) with
        | Some entity -> trim (from + (Regexp.span entity).start)
        | None -> stop)
    | _ -> stop
  in
  match exec_at url_re input from with
  | None -> -1
  | Some url -> (
      let stop = (Regexp.span url).stop in
      let domain = Regexp.Utf16.sub input ~start:from ~stop in
      match exec last_two_domain_words domain with
      | Some domain ->
          let words = Regexp.span domain in
          if count text (from + words.start) (from + words.stop) 95 > 0 then -1
          else trim stop
      | None -> -1)

let autolink_email_end text input from =
  match exec_at email_re input from with
  | None -> -1
  | Some email -> (
      let stop = (Regexp.span email).stop in
      match Text.get text (stop - 1) with
      | 95 | 45 -> -1
      | 46 -> stop - 1
      | _ -> stop)

let parse_autolink cx next abs_pos =
  let offset = Inline_context.offset cx in
  let text = Inline_context.text cx in
  let pos = abs_pos - offset in
  if
    (not (ascii_word next || next = 46 || next = 43 || next = 45))
    || (pos <> 0 && ascii_word (Text.get text (pos - 1)))
  then -1
  else
    let input = Inline_context.regexp_text cx in
    match exec_at autolink_re input pos with
    | None -> -1
    | Some prefix ->
        let prefix_end = (Regexp.span prefix).stop in
        let has_group group = Option.is_some (Regexp.capture prefix group) in
        let stop =
          if has_group 1 || has_group 2 then
            let stop = autolink_url_end text input prefix_end in
            if stop >= 0 && Inline_context.has_open_link cx then
              let link = Regexp.Utf16.sub input ~start:pos ~stop in
              match exec no_bracket link with
              | Some unbracketed -> pos + (Regexp.span unbracketed).stop
              | None -> stop
            else stop
          else if has_group 3 then autolink_email_end text input pos
          else
            let stop = autolink_email_end text input prefix_end in
            if stop >= 0 && Text.get text pos = 120 then
              match exec_at xmpp_resource_re input stop with
              | Some resource -> (Regexp.span resource).stop
              | None -> stop
            else stop
        in
        if stop < 0 then -1
        else
          Inline_context.add_element cx
            (Inline_context.elt cx "URL" abs_pos (stop + offset))

let autolink =
  config ~parse_inline:[ inline_parser "Autolink" parse_autolink ] ()

let gfm = Extensions [ table; task_list; strikethrough; autolink ]

let parse_sub_super ch name mark cx next pos =
  let open Inline_context in
  if next <> ch || char cx (pos + 1) = ch then -1
  else
    let stop = end_ cx in
    let rec loop i elts =
      if i >= stop then -1
      else
        let next = char cx i in
        if next = ch then
          let children = List.rev (elt cx mark i (i + 1) :: elts) in
          add_element cx (elt ~children cx name pos (i + 1))
        else if next = 92 then loop (i + 2) (elt cx "Escape" i (i + 2) :: elts)
        else if space next then -1
        else loop (i + 1) elts
    in
    loop (pos + 1) [ elt cx mark pos (pos + 1) ]

let sub_super ch name =
  let mark = name ^ "Mark" in
  config
    ~define_nodes:
      [
        node ~style:[ Tags.special Tags.content ] name;
        node ~style:[ Tags.processing_instruction ] mark;
      ]
    ~parse_inline:[ inline_parser name (parse_sub_super ch name mark) ]
    ()

let superscript = sub_super 94 "Superscript"
let subscript = sub_super 126 "Subscript"

let parse_emoji cx next pos =
  let open Inline_context in
  if next <> 58 || not (ascii_word (char cx (pos + 1))) then -1
  else
    let rec loop i =
      let next = char cx i in
      if ascii_word next then loop (i + 1)
      else if next = 58 then add_element cx (elt cx "Emoji" pos (i + 1))
      else -1
    in
    loop (pos + 2)

let emoji =
  config
    ~define_nodes:[ node ~style:[ Tags.character ] "Emoji" ]
    ~parse_inline:[ inline_parser "Emoji" parse_emoji ]
    ()
