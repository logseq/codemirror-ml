(* Ported from @lezer/markdown 1.8.2, src/markdown.ts.
   https://code.haverbeke.berlin/lezer/markdown
   Upstream revision: 8d0600bd5aaf3b16c54399c0c19aa833079a9534.

   MIT License

   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin> and others

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

module Text = Lezer_common.Input.Text
module Regexp = Codemirror_regexp

type delimiter_type = {
  identity : unit ref;
  resolve : string option;
  mark : string option;
}

module Delimiter_type = struct
  let create ?resolve ?mark () = { identity = ref (); resolve; mark }
end

let same_type left right = left.identity == right.identity
let link_start = Delimiter_type.create ()
let image_start = Delimiter_type.create ()

let emphasis_asterisk =
  Delimiter_type.create ~resolve:"Emphasis" ~mark:"EmphasisMark" ()

let emphasis_underscore =
  Delimiter_type.create ~resolve:"Emphasis" ~mark:"EmphasisMark" ()

type delimiter = { from : int; to_ : int; type_ : delimiter_type }
type marker = { delimiter : delimiter; open_ : bool; close : bool; size : int }
type part = Empty | Element of Element.t | Marker of marker

type 'parser t = {
  parser : 'parser;
  node_id : 'parser -> string -> int;
  text : Text.t;
  offset : int;
  regexp_input : Regexp.Utf16.t Lazy.t;
  mutable parts : part array;
  mutable count : int;
}

let parser context = context.parser
let text context = context.text
let offset context = context.offset
let regexp_text context = Lazy.force context.regexp_input
let end_ context = context.offset + Text.length context.text

let code_unit text pos =
  if pos >= 0 && pos < Text.length text then Text.get text pos else -1

let char context pos = code_unit context.text (pos - context.offset)

let slice context ~from ~to_ =
  Text.slice context.text ~from:(from - context.offset)
    ~to_:(to_ - context.offset)

let space = function 32 | 9 | 10 | 13 -> true | _ -> false

let rec skip_text_space text from =
  if space (code_unit text from) then skip_text_space text (from + 1) else from

let skip_space context from =
  skip_text_space context.text (from - context.offset) + context.offset

let elt ?children context name from to_ =
  Element.make ?children (context.node_id context.parser name) from to_

let tree_elt = Element.of_tree

let insert_part context index part =
  if context.count = Array.length context.parts then (
    let parts = Array.make (max 8 (context.count * 2)) Empty in
    Array.blit context.parts 0 parts 0 context.count;
    context.parts <- parts);
  if index < context.count then
    Array.blit context.parts index context.parts (index + 1)
      (context.count - index);
  context.parts.(index) <- part;
  context.count <- context.count + 1

let add_element context element =
  (* Upstream's Element check skips TreeElements while preserving part indices. *)
  let part = if Element.is_tree element then Empty else Element element in
  insert_part context context.count part;
  Element.to_ element

let add_delimiter context type_ ~from ~to_ ~open_ ~close =
  let marker =
    { delimiter = { from; to_; type_ }; open_; close; size = to_ - from }
  in
  insert_part context context.count (Marker marker);
  to_

let rec find_marker context ~start ~stop matches =
  if start < stop then None
  else
    match context.parts.(start) with
    | Marker marker when matches marker -> Some (start, marker)
    | _ -> find_marker context ~start:(start - 1) ~stop matches

let is_link_start type_ =
  same_type type_ link_start || same_type type_ image_start

let find_link_start context =
  find_marker context ~start:(context.count - 1) ~stop:0 (fun marker ->
      is_link_start marker.delimiter.type_)

let has_open_link context = Option.is_some (find_link_start context)

let find_opening_delimiter context type_ =
  find_marker context ~start:(context.count - 1) ~stop:0 (fun marker ->
      marker.open_ && same_type type_ marker.delimiter.type_)
  |> Option.map fst

let get_delimiter_at context index =
  if index < 0 || index >= context.count then None
  else
    match context.parts.(index) with
    | Marker marker -> Some marker.delimiter
    | Empty | Element _ -> None

let is_emphasis type_ =
  same_type type_ emphasis_asterisk || same_type type_ emphasis_underscore

let markers_match ~emphasis closing opening =
  opening.open_
  && same_type opening.delimiter.type_ closing.delimiter.type_
  && not
       (emphasis
       && (closing.open_ || opening.close)
       && (opening.size + closing.size) mod 3 = 0
       && (opening.size mod 3 <> 0 || closing.size mod 3 <> 0))

let wrap_markers context ~emphasis ~name left opening right closing =
  let opener = opening.delimiter and closer = closing.delimiter in
  let name, from, to_ =
    if emphasis then
      let size =
        min 2 (min (opener.to_ - opener.from) (closer.to_ - closer.from))
      in
      ( (if size = 1 then "Emphasis" else "StrongEmphasis"),
        opener.to_ - size,
        closer.from + size )
    else (name, opener.from, closer.to_)
  in
  let opening_mark =
    match opener.type_.mark with
    | Some mark when mark <> "" -> Some (elt context mark from opener.to_)
    | _ -> None
  in
  let children =
    ref
      (match closer.type_.mark with
      | Some mark when mark <> "" -> [ elt context mark closer.from to_ ]
      | _ -> [])
  in
  for index = right - 1 downto left + 1 do
    (match context.parts.(index) with
    | Element element -> children := element :: !children
    | Empty | Marker _ -> ());
    context.parts.(index) <- Empty
  done;
  let children =
    match opening_mark with Some mark -> mark :: !children | None -> !children
  in
  let element = elt ~children context name from to_ in
  (* Keep original run sizes for the emphasis rule of three. *)
  context.parts.(left) <-
    (if emphasis && opener.from <> from then
       Marker { opening with delimiter = { opener with to_ = from } }
     else Empty);
  context.parts.(right) <- Element element;
  if emphasis && closer.to_ <> to_ then
    insert_part context (right + 1)
      (Marker { closing with delimiter = { closer with from = to_ } })

let resolve_markers context from =
  let rec resolve index =
    if index < context.count then (
      (match context.parts.(index) with
      | Marker
          ({
             delimiter = { type_ = { resolve = Some name; _ }; _ };
             close = true;
             _;
           } as closing)
        when name <> "" -> (
          let emphasis = is_emphasis closing.delimiter.type_ in
          match
            find_marker context ~start:(index - 1) ~stop:from
              (markers_match ~emphasis closing)
          with
          | Some (left, opening) ->
              wrap_markers context ~emphasis ~name left opening index closing
          | None -> ())
      | _ -> ());
      resolve (index + 1))
  in
  resolve from;
  let result = ref [] in
  for index = context.count - 1 downto from do
    match context.parts.(index) with
    | Element element -> result := element :: !result
    | Empty | Marker _ -> ()
  done;
  !result

let take_content context start_index =
  let content = resolve_markers context start_index in
  Array.fill context.parts start_index (context.count - start_index) Empty;
  context.count <- start_index;
  content

let parse_url text ~start ~offset =
  let length = Text.length text in
  let found to_ =
    `Found (Element.make Node_ids.url (start + offset) (to_ + offset))
  in
  if code_unit text start = 60 then
    let rec scan pos escaped =
      if pos >= length then `Incomplete
      else
        let next = code_unit text pos in
        if next = 62 && not escaped then found (pos + 1)
        else if (next = 60 && not escaped) || next = 10 then `Invalid
        else scan (pos + 1) (next = 92)
    in
    scan (start + 1) false
  else
    let rec scan pos depth escaped =
      if pos >= length then pos
      else
        let next = code_unit text pos in
        if space next then pos
        else if escaped then scan (pos + 1) depth false
        else
          match next with
          | 40 -> scan (pos + 1) (depth + 1) false
          | 41 -> if depth = 0 then pos else scan (pos + 1) (depth - 1) false
          | _ -> scan (pos + 1) depth (next = 92)
    in
    let stop = scan start 0 false in
    if stop > start then found stop
    else if stop = length then `Incomplete
    else `Invalid

let parse_link_title text ~start ~offset =
  match code_unit text start with
  | (39 | 34 | 40) as delimiter ->
      let close = if delimiter = 40 then 41 else delimiter in
      let length = Text.length text in
      let rec scan pos escaped =
        if pos >= length then `Incomplete
        else
          let next = code_unit text pos in
          if escaped then scan (pos + 1) false
          else if next = close then
            `Found
              (Element.make Node_ids.link_title (start + offset)
                 (pos + 1 + offset))
          else scan (pos + 1) (next = 92)
      in
      scan (start + 1) false
  | _ -> `Invalid

let parse_link_label text ~start ~offset ~require_non_ws =
  let stop = min (Text.length text) (start + 1001) in
  let rec scan pos escaped require_non_ws =
    if pos >= stop then `Incomplete
    else if escaped then scan (pos + 1) false require_non_ws
    else
      match code_unit text pos with
      | 93 ->
          if require_non_ws then `Invalid
          else
            `Found
              (Element.make Node_ids.link_label (start + offset)
                 (pos + 1 + offset))
      | 91 -> `Invalid
      | next -> scan (pos + 1) (next = 92) (require_non_ws && space next)
  in
  scan (start + 1) false require_non_ws

let regexp_input text = Regexp.Utf16.init (Text.length text) (Text.get text)

let compile_regexp ?flags pattern =
  Regexp.compile ?flags (regexp_input (Text.of_utf8 pattern))

let regexp ?flags pattern =
  match compile_regexp ?flags pattern with
  | Ok regexp -> regexp
  | Error _ -> failwith ("Lezer Markdown: invalid inline regexp " ^ pattern)

let escapable = {ascii|!"#$%&'()*+,-./:;<=>?@[\]^_`{|}~|ascii}

let is_escapable ch =
  ch >= 0 && ch < 128 && String.contains escapable (Char.chr ch)

let punctuation =
  match compile_regexp ~flags:"u" {|[\p{S}|\p{P}]|} with
  | Ok regexp -> regexp
  | Error _ ->
      regexp {re|[!"#$%&'()*+,\-.\/:;<=>?@\[\\\]^_`{|}~\xA1\u2010-\u2027]|re}

let is_punctuation text =
  match Text.length text with
  | 0 -> false
  | 1 when Text.get text 0 < 128 -> is_escapable (Text.get text 0)
  | _ ->
      let matched, _ = Regexp.exec punctuation (regexp_input text) in
      Option.is_some matched

let is_js_space = function
  | 0x09 | 0x0A | 0x0B | 0x0C | 0x0D | 0x20 | 0xA0 | 0x1680 | 0x2028 | 0x2029
  | 0x202F | 0x205F | 0x3000 | 0xFEFF ->
      true
  | ch -> ch >= 0x2000 && ch <= 0x200A

let is_space_or_empty text =
  let length = Text.length text in
  let rec scan pos =
    pos < length && (is_js_space (Text.get text pos) || scan (pos + 1))
  in
  length = 0 || scan 0

let add ?children context name from to_ =
  add_element context (elt ?children context name from to_)

let parse_escape context next start =
  if next = 92 && is_escapable (char context (start + 1)) then
    add context "Escape" start (start + 2)
  else -1

let is_digit ch = ch >= 48 && ch <= 57
let is_ascii_alpha ch = (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122)
let is_word ch = is_digit ch || is_ascii_alpha ch || ch = 95
let is_hex ch = is_digit ch || (ch >= 65 && ch <= 70) || (ch >= 97 && ch <= 102)

let parse_entity context next start =
  if next <> 38 then -1
  else
    let stop = min (end_ context) (start + 31) in
    let first = start + 1 in
    let first, valid =
      if char context first <> 35 then (first, is_word)
      else
        match char context (first + 1) with
        | 88 | 120 -> (first + 2, is_hex)
        | _ -> (first + 1, is_digit)
    in
    let rec scan pos =
      if pos < stop && valid (char context pos) then scan (pos + 1) else pos
    in
    let pos = scan first in
    if pos > first && pos < stop && char context pos = 59 then
      add context "Entity" start (pos + 1)
    else -1

let parse_inline_code context next start =
  if next <> 96 || (start <> 0 && char context (start - 1) = 96) then -1
  else
    let pos = ref (start + 1) in
    while char context !pos = 96 do
      incr pos
    done;
    let size = !pos - start in
    let rec scan pos run =
      if pos >= end_ context then -1
      else if char context pos <> 96 then scan (pos + 1) 0
      else if run + 1 = size && char context (pos + 1) <> 96 then
        let to_ = pos + 1 in
        add context "InlineCode" start to_
          ~children:
            [
              elt context "CodeMark" start (start + size);
              elt context "CodeMark" (to_ - size) to_;
            ]
      else scan (pos + 1) (run + 1)
    in
    scan !pos 0

let autolink_pattern =
  regexp ~flags:"i"
    {re|^(?:[a-z][-\w+.]+:[^\s>]+|[a-z\d.!#$%&'*+/=?^_`{|}~-]+@[a-z\d](?:[a-z\d-]{0,61}[a-z\d])?(?:\.[a-z\d](?:[a-z\d-]{0,61}[a-z\d])?)*)>|re}

let html_patterns =
  [
    ("Comment", regexp {|^!--(?:-?>|[^]*?-->)|});
    ("ProcessingInstruction", regexp {|^\?[^]*?\?>|});
    ( "HTMLTag",
      regexp
        {|^(?:![A-Z][^]*?>|!\[CDATA\[[^]*?\]\]>|\/[a-zA-Z][\w-]*\s*>|[a-zA-Z][\w-]*(\s+[a-zA-Z:_][\w-.:]*(?:\s*=\s*(?:[^\s"'=<>`]+|'[^']*'|"[^"]*"))?)*\s*\/?>)|}
    );
  ]

let parse_html_tag context next start =
  if next <> 60 || start = end_ context - 1 then -1
  else
    let input = Lazy.force context.regexp_input in
    let suffix = start + 1 - context.offset in
    let match_end pattern =
      let matched, _ = Regexp.exec_suffix pattern input ~start:suffix in
      Option.map (fun matched -> start + 1 + (Regexp.span matched).stop) matched
    in
    match match_end autolink_pattern with
    | Some to_ ->
        add context "Autolink" start to_
          ~children:
            [
              elt context "LinkMark" start (start + 1);
              elt context "URL" (start + 1) (to_ - 1);
              elt context "LinkMark" (to_ - 1) to_;
            ]
    | None ->
        let rec scan = function
          | [] -> -1
          | (name, pattern) :: rest -> (
              match match_end pattern with
              | Some to_ -> add context name start to_
              | None -> scan rest)
        in
        scan html_patterns

let parse_emphasis context next start =
  if next <> 95 && next <> 42 then -1
  else
    let pos = ref (start + 1) in
    while char context !pos = next do
      incr pos
    done;
    let before = slice context ~from:(start - 1) ~to_:start in
    let after = slice context ~from:!pos ~to_:(!pos + 1) in
    let punct_before = is_punctuation before
    and punct_after = is_punctuation after in
    let space_before = is_space_or_empty before
    and space_after = is_space_or_empty after in
    let left =
      (not space_after) && ((not punct_after) || space_before || punct_before)
    in
    let right =
      (not space_before) && ((not punct_before) || space_after || punct_after)
    in
    let open_ = left && (next = 42 || (not right) || punct_before) in
    let close = right && (next = 42 || (not left) || punct_after) in
    let type_ = if next = 95 then emphasis_underscore else emphasis_asterisk in
    add_delimiter context type_ ~from:start ~to_:!pos ~open_ ~close

let parse_hard_break context next start =
  if next = 92 && char context (start + 1) = 10 then
    add context "HardBreak" start (start + 2)
  else if next = 32 then (
    let pos = ref (start + 1) in
    while char context !pos = 32 do
      incr pos
    done;
    if char context !pos = 10 && !pos >= start + 2 then
      add context "HardBreak" start (!pos + 1)
    else -1)
  else -1

let parse_link context next start =
  if next = 91 then
    add_delimiter context link_start ~from:start ~to_:(start + 1) ~open_:true
      ~close:false
  else -1

let parse_image context next start =
  if next = 33 && char context (start + 1) = 91 then
    add_delimiter context image_start ~from:start ~to_:(start + 2) ~open_:true
      ~close:false
  else -1

let found = function
  | `Found element -> Some element
  | `Invalid | `Incomplete -> None

let link_tail context from =
  let offset = context.offset in
  match char context from with
  | 40 ->
      let pos = skip_space context (from + 1) in
      let destination =
        found (parse_url context.text ~start:(pos - offset) ~offset)
      in
      let pos, title =
        match destination with
        | None -> (pos, None)
        | Some destination -> (
            let after_destination = Element.to_ destination in
            let pos = skip_space context after_destination in
            if pos = after_destination then (pos, None)
            else
              match
                found
                  (parse_link_title context.text ~start:(pos - offset) ~offset)
              with
              | None -> (pos, None)
              | Some title ->
                  (skip_space context (Element.to_ title), Some title))
      in
      if char context pos = 41 then
        let to_ = pos + 1 in
        let children =
          elt context "LinkMark" from (from + 1)
          :: (Option.to_list destination @ Option.to_list title
             @ [ elt context "LinkMark" pos to_ ])
        in
        (to_, children)
      else (from, [])
  | 91 -> (
      match
        found
          (parse_link_label context.text ~start:(from - offset) ~offset
             ~require_non_ws:false)
      with
      | Some label -> (Element.to_ label, [ label ])
      | None -> (from, []))
  | _ -> (from, [])

let finish_link context content ~image from end_of_content =
  let to_, tail = link_tail context end_of_content in
  let children =
    elt context "LinkMark" from (from + if image then 2 else 1)
    :: (content
       @ (elt context "LinkMark" (end_of_content - 1) end_of_content :: tail))
  in
  elt ~children context (if image then "Image" else "Link") from to_

let parse_link_end context next start =
  if next <> 93 then -1
  else
    match find_link_start context with
    | None -> -1
    | Some (index, marker) ->
        let has_suffix =
          match char context (start + 1) with 40 | 91 -> true | _ -> false
        in
        if
          (not (marker.open_ || marker.close))
          || (skip_space context marker.delimiter.to_ = start && not has_suffix)
        then (
          context.parts.(index) <- Empty;
          -1)
        else
          let content = take_content context index in
          let image = same_type marker.delimiter.type_ image_start in
          let link =
            finish_link context content ~image marker.delimiter.from (start + 1)
          in
          if not image then
            for index = 0 to index - 1 do
              match context.parts.(index) with
              | Marker marker when same_type marker.delimiter.type_ link_start
                ->
                  context.parts.(index) <-
                    Marker { marker with open_ = false; close = false }
              | _ -> ()
            done;
          add_element context link

let defaults =
  [
    ("Escape", parse_escape);
    ("Entity", parse_entity);
    ("InlineCode", parse_inline_code);
    ("HTMLTag", parse_html_tag);
    ("Emphasis", parse_emphasis);
    ("HardBreak", parse_hard_break);
    ("Link", parse_link);
    ("Image", parse_image);
    ("LinkEnd", parse_link_end);
  ]

let parse ~parser ~node_id parsers text ~offset =
  let context =
    {
      parser;
      node_id;
      text;
      offset;
      regexp_input = lazy (regexp_input text);
      parts = [||];
      count = 0;
    }
  in
  let stop = end_ context in
  let rec scan pos =
    if pos >= stop then resolve_markers context 0
    else
      let next = char context pos in
      let rec run = function
        | [] -> scan (pos + 1)
        | token :: rest ->
            let result = token context next pos in
            if result >= 0 then scan result else run rest
      in
      run parsers
  in
  scan offset
