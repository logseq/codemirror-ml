(* Ported from @lezer/markdown 1.8.2, src/markdown.ts (MIT). *)
open Lezer_common
module Text = Input.Text
module Id = Node_ids
module Element = Element
module Highlight = Codemirror_ml_lezer_highlight.Highlight

module Tree_identity = Hashtbl.Make (struct
  type t = Tree.t

  let equal = ( == )
  let hash = Tree.identity_hash
end)

let length = Text.length

let get text pos =
  if pos < 0 || pos >= length text then -1 else Text.get text pos

let slice text from to_ = Text.slice text ~from ~to_
let append = Codemirror_unicode.Utf16.append
let concat = Codemirror_unicode.Utf16.concat
let newline = Text.of_utf8 "\n"
let space = function 9 | 10 | 13 | 32 -> true | _ -> false
let digit ch = ch >= 48 && ch <= 57

let rec skip_space text pos =
  if space (get text pos) then skip_space text (pos + 1) else pos

let rec skip_space_back text pos limit =
  if pos > limit && space (get text (pos - 1)) then
    skip_space_back text (pos - 1) limit
  else pos

let rec skip_char text pos ch =
  if get text pos = ch then skip_char text (pos + 1) ch else pos

type block_result = No_match | Parsed | Composite
type delimiter_type = Inline.delimiter_type

type t = {
  node_set : Node_set.t;
  node_ids : (string, int) Hashtbl.t;
  block_parsers : block_parser list;
  end_leaf : (block_context -> line -> leaf_block -> bool) list;
  skip_markup : (composite_block -> block_context -> line -> bool) option array;
  inline_parsers : (string * (inline_context -> int -> int -> int) option) list;
  inline_tokens : (inline_context -> int -> int -> int) list;
  wrappers : Parser.parse_wrapper list;
  as_parser : Parser.t Lazy.t;
}

and inline_context = t Inline.t

and inline_parser = {
  inline_name : string;
  inline_before : string option;
  inline_after : string option;
  token : inline_context -> int -> int -> int;
}

and block_parser = {
  block_name : string;
  block_before : string option;
  block_after : string option;
  eager : (block_context -> line -> block_result) option;
  leaf : (block_context -> leaf_block -> leaf_block_parser option) option;
  interrupt : (block_context -> line -> leaf_block -> bool) option;
}

and leaf_block_parser = {
  next_line : block_context -> line -> leaf_block -> bool;
  finish : block_context -> leaf_block -> bool;
}

and block_context = {
  parser : t;
  input : Input.t;
  ranges : Range.t array;
  limit : int;
  line : line;
  fragments : Fragment_cursor.t option;
  placeholders : Tree.t Tree_identity.t;
  mutable stack : composite_block list;
  mutable depth : int;
  mutable block : composite_block;
  mutable stopped_at : int option;
  mutable at_end : bool;
  mutable absolute_line_start : int;
  mutable absolute_line_end : int;
  mutable line_start : int;
  mutable range_i : int;
}

and composite_block = {
  kind : int;
  value : int;
  from : int;
  hash : int;
  hash_props : Node_prop.tree_scope Node_prop.binding list;
  mutable end_ : int;
  mutable children : (int * Tree.child) list;
  mutable blank_first_line : bool;
}

and line = {
  mutable text : Text.t;
  mutable base_indent : int;
  mutable base_pos : int;
  mutable handled : int;
  mutable markers : Element.t list;
  mutable pos : int;
  mutable indent : int;
  mutable next : int;
}

and leaf_block = {
  start : int;
  mutable segments : Text.t list;
  mutable cached_content : Text.t option;
  mutable content_length : int;
  mutable marks : Element.t list;
  mutable parsers :
    ((block_context -> leaf_block -> leaf_block_parser option)
    * leaf_block_parser)
    list;
}

type node_spec = {
  name : string;
  block_node : bool;
  composite : (block_context -> line -> int -> bool) option;
  styles : (string * Highlight.Tag.t list) list;
}

type config = {
  props : Node_type.prop_source list;
  define_nodes : node_spec list;
  parse_block : block_parser list;
  parse_inline : inline_parser list;
  remove : string list;
  wrap : Parser.parse_wrapper option;
}

type extension = Config of config | Extensions of extension list
type markdown_parser = t

let node_set p = p.node_set
let as_parser p = Lazy.force p.as_parser

let node_id p name =
  match Hashtbl.find_opt p.node_ids name with
  | Some found -> found
  | None -> invalid_arg ("Unknown Markdown node type '" ^ name ^ "'")

let parse_inline p text ~offset =
  Inline.parse ~parser:p ~node_id p.inline_tokens text ~offset

let count_indent ?(from = 0) ?(indent = 0) line to_ =
  let col = ref indent in
  for i = from to to_ - 1 do
    col := !col + if get line.text i = 9 then 4 - (!col mod 4) else 1
  done;
  !col

let find_column line goal =
  let rec loop i col =
    if i >= length line.text || col >= goal then i
    else
      let width = if get line.text i = 9 then 4 - (col mod 4) else 1 in
      loop (i + 1) (col + width)
  in
  loop 0 0

let forward_inner line =
  let pos = skip_space line.text line.base_pos in
  line.indent <- count_indent line pos ~from:line.pos ~indent:line.indent;
  line.pos <- pos;
  line.next <- get line.text pos

let forward line = if line.base_pos > line.pos then forward_inner line

let reset_line line text =
  line.text <- text;
  line.base_indent <- 0;
  line.base_pos <- 0;
  line.pos <- 0;
  line.indent <- 0;
  forward_inner line;
  line.handled <- 1;
  line.markers <- []

let move_base line to_ =
  line.base_pos <- to_;
  line.base_indent <- count_indent line to_ ~from:line.pos ~indent:line.indent

let move_base_column line indent =
  line.base_indent <- indent;
  line.base_pos <- find_column line indent

let markers line = List.rev line.markers
let add_marker line mark = line.markers <- mark :: line.markers
let line_skip_space line from = skip_space line.text from

let scrub line =
  if line.base_indent = 0 then line.text
  else
    let prefix = Text.of_utf8 (String.make line.base_pos ' ') in
    append prefix (slice line.text line.base_pos (length line.text))

let leaf_content leaf =
  match leaf.cached_content with
  | Some text -> text
  | None ->
      let text = concat (List.rev leaf.segments) in
      leaf.cached_content <- Some text;
      text

let create_leaf start content =
  {
    start;
    segments = [ content ];
    cached_content = Some content;
    content_length = length content;
    marks = [];
    parsers = [];
  }

let extend_leaf leaf line =
  let text = scrub line in
  leaf.segments <- text :: newline :: leaf.segments;
  leaf.cached_content <- None;
  leaf.content_length <- leaf.content_length + 1 + length text;
  leaf.marks <- line.markers @ leaf.marks

let create_block kind value from parent_hash end_ =
  let open Int32 in
  let hash =
    to_int
      (add
         (add
            (add (of_int parent_hash) (shift_left (of_int parent_hash) 8))
            (of_int kind))
         (shift_left (of_int value) 4))
  in
  let hash_props = [ Node_prop.bind Node_prop.context_hash hash ] in
  {
    kind;
    value;
    from;
    hash;
    hash_props;
    end_;
    children = [];
    blank_first_line = false;
  }

let block_add_child bl child pos =
  let tree =
    if Tree.prop child Node_prop.context_hash = Some bl.hash then child
    else if Tree.prop_values child = [] then
      Tree.with_prop child Node_prop.context_hash bl.hash
    else
      Tree.make ~props:bl.hash_props (Tree.node_type child)
        (Tree.children child) ~length:(Tree.length child)
  in
  bl.children <- (pos, Tree.Node tree) :: bl.children

let block_to_tree node_set bl end_ =
  let end_ =
    match bl.children with
    | (pos, Tree.Node tree) :: _ -> max end_ (bl.from + pos + Tree.length tree)
    | _ -> end_
  in
  let make_anon children ~length =
    Tree.make ~props:bl.hash_props Node_type.none children ~length
  in
  Tree.make
    (Node_set.get node_set bl.kind)
    (Array.of_list (List.rev bl.children))
    ~length:(end_ - bl.from)
  |> Tree_build.balance ~make_tree:make_anon

let prev_line_end cx = if cx.at_end then cx.line_start else cx.line_start - 1
let add_tree cx tree from = block_add_child cx.block tree (from - cx.block.from)

let add_node ?to_ cx id from =
  let to_ = match to_ with Some n -> n | None -> prev_line_end cx in
  let tree =
    Tree.make (Node_set.get cx.parser.node_set id) [||] ~length:(to_ - from)
  in
  add_tree cx tree from

let add_element cx elt =
  add_tree cx (Element.to_tree cx.parser.node_set elt) (Element.from elt)

let add_leaf_element cx leaf elt =
  let children =
    Element.inject_marks (Element.children elt) (List.rev leaf.marks)
  in
  add_element cx
    (Element.make ~children (Element.type_id elt) (Element.from elt)
       (Element.to_ elt))

let start_context cx kind start value =
  let bl =
    create_block kind value (cx.line_start + start) cx.block.hash
      (cx.line_start + length cx.line.text)
  in
  cx.depth <- cx.depth + 1;
  cx.block <- bl;
  cx.stack <- bl :: cx.stack

let finish_context cx =
  match cx.stack with
  | bl :: parent :: rest ->
      block_add_child parent
        (block_to_tree cx.parser.node_set bl bl.end_)
        (bl.from - parent.from);
      cx.depth <- cx.depth - 1;
      cx.stack <- parent :: rest;
      cx.block <- parent
  | _ -> invalid_arg "Cannot close the Markdown document context"

let line_chunk_at cx pos =
  let chunk = Input.chunk cx.input ~from:pos in
  let limit = min (length chunk) (cx.limit - pos) in
  let rec end_of_line i =
    if i = limit || get chunk i = 10 then i else end_of_line (i + 1)
  in
  let end_ =
    if Input.line_chunks cx.input then
      if limit = 1 && get chunk 0 = 10 then 0 else limit
    else end_of_line 0
  in
  slice chunk 0 end_

let scan_line cx start =
  if start >= cx.limit then (slice newline 0 0, start)
  else
    let rec scan range_i text text_offset end_ =
      if cx.ranges.(range_i).to_ >= end_ then (text, end_)
      else
        let next_start = cx.ranges.(range_i + 1).from in
        let after = line_chunk_at cx next_start in
        let text =
          append (slice text 0 (cx.ranges.(range_i).to_ - text_offset)) after
        in
        let end_ = next_start + length after in
        scan (range_i + 1) text (end_ - length text) end_
    in
    let text = line_chunk_at cx start in
    scan cx.range_i text cx.absolute_line_start (start + length text)

let read_line cx =
  let line = cx.line in
  let text, end_ = scan_line cx cx.absolute_line_start in
  cx.absolute_line_end <- end_;
  reset_line line text;
  match cx.stack with
  | [ _ ] -> ()
  | stack -> (
      let rec contexts = function
        | [] -> ()
        | bl :: nested ->
            let handler =
              match cx.parser.skip_markup.(bl.kind) with
              | Some handler -> handler
              | None ->
                  invalid_arg
                    ("Unhandled Markdown block context "
                    ^ Node_type.name (Node_set.get cx.parser.node_set bl.kind))
            in
            let previous_marks = line.markers in
            let continued = handler bl cx line in
            if (not continued) && line.markers != previous_marks then
              bl.end_ <- Element.to_ (List.hd line.markers);
            forward line;
            if continued then (
              line.handled <- line.handled + 1;
              contexts nested)
      in
      match List.rev stack with
      | _ :: nested -> contexts nested
      | [] -> assert false)

let move_range_index cx =
  let last = Array.length cx.ranges - 1 in
  while
    cx.range_i < last && cx.absolute_line_start >= cx.ranges.(cx.range_i).to_
  do
    cx.range_i <- cx.range_i + 1;
    cx.absolute_line_start <-
      max cx.absolute_line_start cx.ranges.(cx.range_i).from
  done

let next_line cx =
  cx.line_start <- cx.line_start + length cx.line.text;
  let more = cx.absolute_line_end < cx.limit in
  if more then (
    cx.line_start <- cx.line_start + 1;
    cx.absolute_line_start <- cx.absolute_line_end + 1;
    move_range_index cx)
  else (
    cx.absolute_line_start <- cx.absolute_line_end;
    cx.at_end <- true);
  read_line cx;
  more

let peek_line cx = fst (scan_line cx (cx.absolute_line_end + 1))
let block_at cx depth = List.nth cx.stack (cx.depth - depth - 1)

let parent_node_type cx depth =
  let block = match depth with None -> cx.block | Some n -> block_at cx n in
  Node_set.get cx.parser.node_set block.kind

module Line = struct
  type t = line

  let text l = l.text
  let base_indent l = l.base_indent
  let base_pos l = l.base_pos
  let pos l = l.pos
  let indent l = l.indent
  let next l = l.next
  let markers = markers
  let skip_space = line_skip_space
  let count_indent = count_indent
  let find_column = find_column
  let move_base = move_base
  let move_base_column = move_base_column
  let add_marker = add_marker
  let scrub = scrub
end

module Leaf_block = struct
  type t = leaf_block

  let start l = l.start
  let content = leaf_content
  let parsers l = List.map snd l.parsers

  let has_parser l factory =
    List.exists (fun (create, _) -> create == factory) l.parsers
end

module Block_context = struct
  type t = block_context

  let parser cx = cx.parser
  let line_start cx = cx.line_start
  let depth cx = cx.depth
  let parent_node_type = parent_node_type
  let parent_type cx depth = Node_type.name (parent_node_type cx depth)
  let prev_line_end = prev_line_end
  let next_line = next_line
  let peek_line = peek_line

  let start_composite cx kind ~value ~from =
    start_context cx (node_id cx.parser kind) from value

  let elt ?children cx name from to_ =
    Element.make ?children (node_id cx.parser name) from to_

  let tree_elt = Element.of_tree
  let add_element = add_element
  let add_leaf_element = add_leaf_element
end

module Inline_context = struct
  include (Inline : module type of Inline with type 'p t := 'p Inline.t)

  type t = inline_context
end

module Delimiter_type = struct
  type t = delimiter_type

  let create = Inline.Delimiter_type.create
end

let is_fenced_code line =
  if line.next <> 96 && line.next <> 126 then -1
  else
    let stop = skip_char line.text (line.pos + 1) line.next in
    let rec has_backtick i =
      i < length line.text && (get line.text i = 96 || has_backtick (i + 1))
    in
    if stop < line.pos + 3 || (line.next = 96 && has_backtick stop) then -1
    else stop

let is_blockquote line =
  if line.next <> 62 then -1
  else if get line.text (line.pos + 1) = 32 then 2
  else 1

let is_setext_underline line =
  if (line.next <> 45 && line.next <> 61) || line.indent >= line.base_indent + 4
  then -1
  else
    let stop = skip_char line.text (line.pos + 1) line.next in
    if skip_space line.text stop = length line.text then stop else -1

let in_list cx kind = List.exists (fun bl -> bl.kind = kind) cx.stack

let is_bullet_list cx line breaking =
  if
    (line.next = 45 || line.next = 43 || line.next = 42)
    && (line.pos = length line.text - 1 || space (get line.text (line.pos + 1)))
    && ((not breaking) || in_list cx Id.bullet_list
       || skip_space line.text (line.pos + 2) < length line.text)
  then 1
  else -1

let is_ordered_list cx line breaking =
  let rec scan i = if digit (get line.text i) then scan (i + 1) else i in
  let pos = scan line.pos in
  let next = get line.text pos in
  if
    pos = line.pos
    || pos > line.pos + 9
    || (next <> 46 && next <> 41)
    || (pos < length line.text - 1 && not (space (get line.text (pos + 1))))
    || breaking
       && (not (in_list cx Id.ordered_list))
       && (skip_space line.text (pos + 1) = length line.text
          || pos > line.pos + 1
          || line.next <> 49)
  then -1
  else pos + 1 - line.pos

let is_atx_heading line =
  if line.next <> 35 then -1
  else
    let pos = skip_char line.text (line.pos + 1) 35 in
    let size = pos - line.pos in
    if size > 6 || (pos < length line.text && not (space (get line.text pos)))
    then -1
    else size

let get_list_indent line pos =
  let indent_after = count_indent line pos ~from:line.pos ~indent:line.indent in
  let skipped = skip_space line.text pos in
  let indented = count_indent line skipped ~from:pos ~indent:indent_after in
  if indented >= indent_after + 5 || skipped = length line.text then
    indent_after + 1
  else indented

module Re = Codemirror_regexp

let regex ?flags pattern =
  let text =
    Text.of_utf8 pattern |> Text.to_code_units |> Re.Utf16.of_code_units
  in
  match Re.compile ?flags text with
  | Ok compiled -> compiled
  | Error _ -> invalid_arg ("Invalid Markdown regular expression " ^ pattern)

let regex_text text = Re.Utf16.init (length text) (Text.get text)
let test pattern text = Option.is_some (fst (Re.exec pattern text))

type html_end = Pattern of Re.t | Blank

let html_block_style =
  [|
    ( regex ~flags:"i" {|^<(?:script|pre|style|textarea)(?:\s|>|$)|},
      Pattern (regex ~flags:"i" {|</(?:script|pre|style|textarea)>|}),
      Id.html_block );
    (regex {|^\s*<!--|}, Pattern (regex {|-->|}), Id.comment_block);
    (regex {|^\s*<\?|}, Pattern (regex {|\?>|}), Id.processing_instruction_block);
    (regex {|^\s*<![A-Z]|}, Pattern (regex {|>|}), Id.html_block);
    (regex {|^\s*<!\[CDATA\[|}, Pattern (regex {|\]\]>|}), Id.html_block);
    ( regex ~flags:"i"
        {|^\s*</?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h1|h2|h3|h4|h5|h6|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|nav|noframes|ol|optgroup|option|p|param|section|source|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)(?:\s|/?>|$)|},
      Blank,
      Id.html_block );
    ( regex ~flags:"i"
        {|^\s*(?:</[a-z][\w-]*\s*>|<[a-z][\w-]*(\s+[a-z:_][\w-.]*(?:\s*=\s*(?:[^\s"'=<>`]+|'[^']*'|"[^"]*"))?)*\s*>)\s*$|},
      Blank,
      Id.html_block );
  |]

let is_html_block line breaking =
  if line.next <> 60 then None
  else
    let stop = Array.length html_block_style - if breaking then 1 else 0 in
    let text = regex_text (slice line.text line.pos (length line.text)) in
    let rec find i =
      if i >= stop then None
      else
        let start, terminator, id = html_block_style.(i) in
        if test start text then Some (terminator, id) else find (i + 1)
    in
    find 0

let rec add_code_text marks from to_ =
  match !marks with
  | last :: rest
    when Element.type_id last = Id.code_text && Element.to_ last = from ->
      marks := rest;
      add_code_text marks (Element.from last) to_
  | _ -> marks := Element.make Id.code_text from to_ :: !marks

let add_current_markers marks line = marks := line.markers @ !marks

let parse_indented_code cx line =
  let base = line.base_indent + 4 in
  if line.indent < base then No_match
  else
    let from = cx.line_start + find_column line base in
    let to_ = ref (cx.line_start + length line.text) in
    let marks = ref [] and pending = ref [] in
    add_code_text marks from !to_;
    let rec lines () =
      if next_line cx && line.handled >= cx.depth then
        if line.pos = length line.text then (
          add_code_text pending (cx.line_start - 1) cx.line_start;
          add_current_markers pending line;
          lines ())
        else if line.indent >= base then (
          List.iter
            (fun mark ->
              if Element.type_id mark = Id.code_text then
                add_code_text marks (Element.from mark) (Element.to_ mark)
              else marks := mark :: !marks)
            (List.rev !pending);
          pending := [];
          add_code_text marks (cx.line_start - 1) cx.line_start;
          add_current_markers marks line;
          to_ := cx.line_start + length line.text;
          let code_start =
            cx.line_start + find_column line (line.base_indent + 4)
          in
          if code_start < !to_ then add_code_text marks code_start !to_;
          lines ())
    in
    lines ();
    line.markers <-
      line.markers
      @ List.filter (fun m -> Element.type_id m <> Id.code_text) !pending;
    add_element cx
      (Element.make ~children:(List.rev !marks) Id.code_block from !to_);
    Parsed

let parse_fenced_code cx line =
  let fence_end = is_fenced_code line in
  if fence_end < 0 then No_match
  else
    let from = cx.line_start + line.pos
    and ch = line.next
    and len = fence_end - line.pos in
    let info_from = skip_space line.text fence_end in
    let info_to = skip_space_back line.text (length line.text) info_from in
    let marks = ref [ Element.make Id.code_mark from (from + len) ] in
    if info_from < info_to then
      marks :=
        Element.make Id.code_info
          (cx.line_start + info_from)
          (cx.line_start + info_to)
        :: !marks;
    let rec lines ~first ~empty ~has_line =
      if next_line cx && line.handled >= cx.depth then
        let i =
          if line.indent - line.base_indent < 4 then
            skip_char line.text line.pos ch
          else line.pos
        in
        if i - line.pos >= len && skip_space line.text i = length line.text then (
          add_current_markers marks line;
          if empty && has_line then
            add_code_text marks (cx.line_start - 1) cx.line_start;
          marks :=
            Element.make Id.code_mark (cx.line_start + line.pos)
              (cx.line_start + i)
            :: !marks;
          ignore (next_line cx))
        else (
          if not first then
            add_code_text marks (cx.line_start - 1) cx.line_start;
          add_current_markers marks line;
          let text_start = cx.line_start + line.base_pos in
          let text_end = cx.line_start + length line.text in
          if text_start < text_end then add_code_text marks text_start text_end;
          lines ~first:false
            ~empty:(empty && first && text_start >= text_end)
            ~has_line:true)
    in
    lines ~first:true ~empty:true ~has_line:false;
    add_element cx
      (Element.make ~children:(List.rev !marks) Id.fenced_code from
         (prev_line_end cx));
    Parsed

let parse_blockquote cx line =
  let size = is_blockquote line in
  if size < 0 then No_match
  else (
    start_context cx Id.blockquote line.pos 0;
    let from = cx.line_start + line.pos in
    add_node cx Id.quote_mark from ~to_:(from + 1);
    move_base line (line.pos + size);
    Composite)

let parse_list cx line kind is_list =
  let size = is_list cx line false in
  if size < 0 then No_match
  else (
    if cx.block.kind <> kind then
      start_context cx kind line.base_pos (get line.text (line.pos + size - 1));
    let new_base = get_list_indent line (line.pos + size) in
    start_context cx Id.list_item line.base_pos (new_base - line.base_indent);
    let from = cx.line_start + line.pos in
    add_node cx Id.list_mark from ~to_:(from + size);
    move_base_column line new_base;
    cx.block.blank_first_line <-
      (if kind = Id.bullet_list then new_base >= length line.text
       else new_base = length line.text);
    Composite)

let parse_atx_heading cx line =
  let size = is_atx_heading line in
  if size < 0 then No_match
  else
    let off = line.pos in
    let from = cx.line_start + off in
    let end_of_space = skip_space_back line.text (length line.text) off in
    let rec back pos =
      if pos > off && get line.text (pos - 1) = line.next then back (pos - 1)
      else pos
    in
    let after = back end_of_space in
    let after =
      if
        after = end_of_space || after = off
        || not (space (get line.text (after - 1)))
      then length line.text
      else after
    in
    let inline =
      parse_inline cx.parser
        (slice line.text (off + size + 1) after)
        ~offset:(from + size + 1)
    in
    let inline =
      if after < length line.text then
        inline
        @ [
            Element.make Id.header_mark (cx.line_start + after)
              (cx.line_start + end_of_space);
          ]
      else inline
    in
    let children = Element.make Id.header_mark from (from + size) :: inline in
    let heading =
      Element.make ~children
        (Id.atx_heading1 - 1 + size)
        from
        (cx.line_start + length line.text)
    in
    ignore (next_line cx);
    add_element cx heading;
    Parsed

let parse_html_block cx line =
  match is_html_block line false with
  | None -> No_match
  | Some (terminator, id) ->
      let from = cx.line_start + line.pos in
      let marks = ref [] in
      let at_terminator () =
        match terminator with
        | Blank ->
            let rec blank i =
              i = length line.text
              || (let ch = get line.text i in
                  ch = 9 || ch = 32)
                 && blank (i + 1)
            in
            blank 0
        | Pattern re -> test re (regex_text line.text)
      in
      let rec lines () =
        if at_terminator () || not (next_line cx) then terminator <> Blank
        else if line.handled < cx.depth then false
        else (
          add_current_markers marks line;
          lines ())
      in
      if lines () then ignore (next_line cx);
      add_element cx
        (Element.make ~children:(List.rev !marks) id from (prev_line_end cx));
      Parsed

let ref_line_end text pos =
  let rec loop i =
    if i = length text || get text i = 10 then i
    else if space (get text i) then loop (i + 1)
    else -1
  in
  loop pos

type reference_stage = Failed | Start | Label | Link | Title

let link_reference _ leaf =
  if get (leaf_content leaf) 0 <> 91 then None
  else
    let start = leaf.start in
    let stage = ref Start and elts = ref [] and pos = ref 0 in
    let next_stage next = function
      | `Found elt ->
          pos := Element.to_ elt - start;
          elts := elt :: !elts;
          stage := next;
          true
      | `Invalid ->
          stage := Failed;
          false
      | `Incomplete -> false
    in
    let rec advance content =
      match !stage with
      | Failed -> -1
      | Start ->
          if
            not
              (next_stage Label
                 (Inline.parse_link_label content ~start:!pos ~offset:start
                    ~require_non_ws:true))
          then -1
          else if get content !pos <> 58 then (
            stage := Failed;
            -1)
          else (
            elts :=
              Element.make Id.link_mark (!pos + start) (!pos + start + 1)
              :: !elts;
            incr pos;
            advance content)
      | Label ->
          if
            next_stage Link
              (Inline.parse_url content ~start:(skip_space content !pos)
                 ~offset:start)
          then advance content
          else -1
      | Link ->
          let skip = skip_space content !pos in
          let title_end =
            if skip <= !pos then 0
            else
              match
                Inline.parse_link_title content ~start:skip ~offset:start
              with
              | `Found elt as found ->
                  let title_end =
                    ref_line_end content (Element.to_ elt - start)
                  in
                  if title_end > 0 then (
                    ignore (next_stage Title found);
                    title_end)
                  else 0
              | _ -> 0
          in
          let end_ =
            if title_end = 0 then ref_line_end content !pos else title_end
          in
          if end_ > 0 && end_ < length content then end_ else -1
      | Title -> ref_line_end content !pos
    in
    let complete cx leaf len =
      add_leaf_element cx leaf
        (Element.make ~children:(List.rev !elts) Id.link_reference start
           (start + len));
      true
    in
    ignore (advance (leaf_content leaf));
    let next_line cx line leaf =
      if !stage = Failed then false
      else
        let content = concat [ leaf_content leaf; newline; scrub line ] in
        let finish = advance content in
        finish >= 0 && finish < length content && complete cx leaf finish
    in
    let finish cx leaf =
      (!stage = Link || !stage = Title)
      && skip_space (leaf_content leaf) !pos = leaf.content_length
      && complete cx leaf leaf.content_length
    in
    Some { next_line; finish }

let setext_heading _ _ =
  let next_line cx line leaf =
    let underline =
      if line.handled < cx.depth then -1 else is_setext_underline line
    in
    if underline < 0 then false
    else
      let id =
        if line.next = 61 then Id.setext_heading1 else Id.setext_heading2
      in
      let mark =
        Element.make Id.header_mark (cx.line_start + line.pos)
          (cx.line_start + underline)
      in
      leaf.marks <- line.markers @ leaf.marks;
      ignore (next_line cx);
      let children =
        parse_inline cx.parser (leaf_content leaf) ~offset:leaf.start @ [ mark ]
      in
      add_leaf_element cx leaf
        (Element.make ~children id leaf.start (prev_line_end cx));
      true
  in
  Some { next_line; finish = (fun _ _ -> false) }

let is_horizontal_rule cx line breaking =
  if line.next <> 42 && line.next <> 45 && line.next <> 95 then false
  else
    let rec count i n =
      if i >= length line.text then n
      else
        let ch = get line.text i in
        if ch = line.next then count (i + 1) (n + 1)
        else if space ch then count (i + 1) n
        else -1
    in
    count (line.pos + 1) 1 >= 3
    && not
         (breaking && line.next = 45
         && is_setext_underline line >= 0
         && line.handled = cx.depth
         && List.exists
              (fun parser ->
                match parser.leaf with
                | Some leaf -> leaf == setext_heading
                | None -> false)
              cx.parser.block_parsers)

let parse_horizontal_rule cx line =
  if not (is_horizontal_rule cx line false) then No_match
  else
    let from = cx.line_start + line.pos in
    ignore (next_line cx);
    add_node cx Id.horizontal_rule from;
    Parsed

let skip_for_list bl cx line =
  if
    line.pos = length line.text
    || bl != cx.block
       && line.indent
          >= (block_at cx (line.handled + 1)).value + line.base_indent
  then true
  else if line.indent >= line.base_indent + 4 then false
  else
    let size =
      (if bl.kind = Id.ordered_list then is_ordered_list else is_bullet_list)
        cx line false
    in
    size > 0
    && (bl.kind <> Id.bullet_list || not (is_horizontal_rule cx line false))
    && get line.text (line.pos + size - 1) = bl.value

let skip_for_blockquote bl cx line =
  if line.next <> 62 then false
  else (
    add_marker line
      (Element.make Id.quote_mark (cx.line_start + line.pos)
         (cx.line_start + line.pos + 1));
    let width = if space (get line.text (line.pos + 1)) then 2 else 1 in
    move_base line (line.pos + width);
    bl.end_ <- cx.line_start + length line.text;
    true)

let skip_for_list_item bl _ line =
  let indent = line.base_indent + bl.value in
  let skip =
    if line.next < 0 then
      not
        (bl.blank_first_line
        && match bl.children with [ _ ] -> true | _ -> false)
    else line.indent >= indent
  in
  if skip then move_base_column line indent;
  skip

let block_parser ?before ?after ?parse ?leaf ?end_leaf name =
  {
    block_name = name;
    block_before = before;
    block_after = after;
    eager = parse;
    leaf;
    interrupt = end_leaf;
  }

let default_blocks =
  [
    block_parser "LinkReference" ~leaf:link_reference;
    block_parser "IndentedCode" ~parse:parse_indented_code;
    block_parser "FencedCode" ~parse:parse_fenced_code;
    block_parser "Blockquote" ~parse:parse_blockquote;
    block_parser "HorizontalRule" ~parse:parse_horizontal_rule;
    block_parser "BulletList" ~parse:(fun cx line ->
        parse_list cx line Id.bullet_list is_bullet_list);
    block_parser "OrderedList" ~parse:(fun cx line ->
        parse_list cx line Id.ordered_list is_ordered_list);
    block_parser "ATXHeading" ~parse:parse_atx_heading;
    block_parser "HTMLBlock" ~parse:parse_html_block;
    block_parser "SetextHeading" ~leaf:setext_heading;
  ]

let default_interrupts =
  [
    (fun _ line _ -> is_atx_heading line >= 0);
    (fun _ line _ -> is_fenced_code line >= 0);
    (fun _ line _ -> is_blockquote line >= 0);
    (fun cx line _ -> is_bullet_list cx line true >= 0);
    (fun cx line _ -> is_ordered_list cx line true >= 0);
    (fun cx line _ -> is_horizontal_rule cx line true);
    (fun _ line _ -> Option.is_some (is_html_block line true));
  ]

let default_markup id =
  if id = Id.blockquote then Some skip_for_blockquote
  else if id = Id.list_item then Some skip_for_list_item
  else if id = Id.bullet_list || id = Id.ordered_list then Some skip_for_list
  else if id = Id.document then Some (fun _ _ _ -> true)
  else None

let to_relative ranges abs =
  let rec loop pos i =
    if i = Array.length ranges || ranges.(i - 1).Range.to_ >= abs then pos
    else loop (pos - (ranges.(i).from - ranges.(i - 1).to_)) (i + 1)
  in
  loop abs 1

let rec inject_gaps ranges range_i tree offset placeholders =
  let start = Syntax_node.from tree + offset in
  let current = ref range_i and offset = ref offset in
  let move_past_next pos inclusive =
    let rec move upto =
      let end_ = ranges.(!current).Range.to_ in
      if
        !current + 1 < Array.length ranges
        && if inclusive then upto >= end_ else upto > end_
      then (
        incr current;
        let size = ranges.(!current).from - end_ in
        offset := !offset + size;
        move (upto + size))
    in
    move pos
  in
  let rec read children = function
    | None -> Array.of_list (List.rev children)
    | Some child ->
        move_past_next (Syntax_node.from child + !offset) true;
        let from = Syntax_node.from child + !offset in
        let reuse =
          Option.bind (Syntax_node.tree child)
            (Tree_identity.find_opt placeholders)
        in
        let node =
          match reuse with
          | Some tree -> tree
          | None when Syntax_node.to_ child + !offset > ranges.(!current).to_ ->
              let node =
                inject_gaps ranges !current child !offset placeholders
              in
              move_past_next (Syntax_node.to_ child + !offset) false;
              node
          | None -> Syntax_node.to_tree child
        in
        read
          ((from - start, Tree.Node node) :: children)
          (Syntax_node.next_sibling child)
  in
  let children = read [] (Syntax_node.first_child tree) in
  move_past_next (Syntax_node.to_ tree + !offset) false;
  let props =
    match Syntax_node.tree tree with None -> [] | Some t -> Tree.prop_values t
  in
  Tree.make ~props
    (Syntax_node.node_type tree)
    children
    ~length:(Syntax_node.to_ tree + !offset - start)

let reuse_fragment cx start =
  match cx.fragments with
  | None -> false
  | Some fragments -> (
      match
        Fragment_cursor.take fragments
          ~pos:(cx.absolute_line_start + start)
          ~line_start:cx.absolute_line_start ~limit:cx.limit
          ~context_hash:cx.block.hash
          ~max_anonymous_size:((cx.line_start - cx.block.from) asr 2)
      with
      | None -> false
      | Some (reused, stop) ->
          List.iter
            (fun (at, tree) ->
              let pos = to_relative cx.ranges at in
              if at + Tree.length tree <= cx.ranges.(cx.range_i).to_ then
                add_tree cx tree pos
              else
                let dummy =
                  Tree.make ~props:cx.block.hash_props
                    (Node_set.get cx.parser.node_set Id.paragraph)
                    [||] ~length:0
                in
                Tree_identity.add cx.placeholders dummy tree;
                add_tree cx dummy pos)
            reused;
          cx.absolute_line_start <- stop;
          cx.line_start <- to_relative cx.ranges stop;
          move_range_index cx;
          if cx.absolute_line_start < cx.limit then (
            cx.line_start <- cx.line_start + 1;
            cx.absolute_line_start <- cx.absolute_line_start + 1)
          else cx.at_end <- true;
          read_line cx;
          true)

let finish_parse cx =
  while cx.depth > 1 do
    finish_context cx
  done;
  let tree = block_to_tree cx.parser.node_set cx.block cx.line_start in
  let tree =
    if Array.length cx.ranges <= 1 then tree
    else
      inject_gaps cx.ranges 0 (Tree.top_node tree) cx.ranges.(0).from
        cx.placeholders
  in
  Partial_parse.Done tree

let finish_leaf cx leaf =
  if not (List.exists (fun (_, parser) -> parser.finish cx leaf) leaf.parsers)
  then
    let children =
      parse_inline cx.parser (leaf_content leaf) ~offset:leaf.start
    in
    let paragraph =
      Element.make ~children Id.paragraph leaf.start
        (leaf.start + leaf.content_length)
    in
    add_leaf_element cx leaf paragraph

let close_contexts cx =
  let rec marks_until marks limit =
    match marks with
    | mark :: rest when Element.from mark < limit ->
        add_node cx (Element.type_id mark) (Element.from mark)
          ~to_:(Element.to_ mark);
        marks_until rest limit
    | remaining -> remaining
  in
  let rec loop marks =
    if cx.line.handled < cx.depth then (
      let marks = marks_until marks cx.block.end_ in
      finish_context cx;
      loop marks)
    else ignore (marks_until marks max_int)
  in
  loop (markers cx.line)

let advance cx =
  if
    Option.fold ~none:false
      ~some:(fun stop -> cx.absolute_line_start > stop)
      cx.stopped_at
  then finish_parse cx
  else
    let line = cx.line in
    let rec nonempty () =
      close_contexts cx;
      line.pos < length line.text || (next_line cx && nonempty ())
    in
    if not (nonempty ()) then finish_parse cx
    else if reuse_fragment cx line.base_pos then Partial_parse.More
    else
      let rec eager = function
        | [] -> No_match
        | { eager = None; _ } :: rest -> eager rest
        | { eager = Some parse; _ } :: rest -> (
            match parse cx line with
            | No_match -> eager rest
            | Parsed -> Parsed
            | Composite ->
                forward line;
                eager cx.parser.block_parsers)
      in
      match eager cx.parser.block_parsers with
      | Parsed -> Partial_parse.More
      | Composite -> assert false
      | No_match ->
          if line.pos = length line.text then
            if next_line cx then Partial_parse.More else finish_parse cx
          else
            let leaf =
              create_leaf (cx.line_start + line.pos)
                (slice line.text line.pos (length line.text))
            in
            leaf.parsers <-
              List.filter_map
                (fun parser ->
                  Option.bind parser.leaf (fun create ->
                      Option.map
                        (fun instance -> (create, instance))
                        (create cx leaf)))
                cx.parser.block_parsers;
            let rec lines () =
              if
                (not (next_line cx))
                || line.pos = length line.text
                || line.indent < line.base_indent + 4
                   && List.exists
                        (fun stop -> stop cx line leaf)
                        cx.parser.end_leaf
              then finish_leaf cx leaf
              else if
                not
                  (List.exists
                     (fun (_, parser) -> parser.next_line cx line leaf)
                     leaf.parsers)
              then (
                extend_leaf leaf line;
                lines ())
            in
            lines ();
            Partial_parse.More

let create_parse parser input fragments ranges =
  let ranges = Array.of_list ranges in
  let start = ranges.(0).Range.from in
  let limit = ranges.(Array.length ranges - 1).to_ in
  let block = create_block Id.document 0 start 0 0 in
  let line =
    {
      text = slice newline 0 0;
      base_indent = 0;
      base_pos = 0;
      handled = 1;
      markers = [];
      pos = 0;
      indent = 0;
      next = -1;
    }
  in
  let cx =
    {
      parser;
      input;
      ranges;
      limit;
      line;
      stack = [ block ];
      depth = 1;
      block;
      fragments =
        (if fragments = [] then None
         else Some (Fragment_cursor.create fragments input));
      placeholders = Tree_identity.create 0;
      stopped_at = None;
      at_end = false;
      absolute_line_start = start;
      absolute_line_end = start;
      line_start = start;
      range_i = 0;
    }
  in
  read_line cx;
  Partial_parse.create
    ~advance:(fun () -> advance cx)
    ~parsed_pos:(fun () -> cx.absolute_line_start)
    ~stop_at:(fun pos -> cx.stopped_at <- Some pos)

let make_parser node_set block_parsers end_leaf skip_markup inline_parsers
    wrappers =
  let types = Node_set.types node_set in
  let node_ids = Hashtbl.create (Array.length types) in
  Array.iter
    (fun node -> Hashtbl.add node_ids (Node_type.name node) (Node_type.id node))
    types;
  let inline_tokens = List.filter_map snd inline_parsers in
  let rec state =
    {
      node_set;
      node_ids;
      block_parsers;
      end_leaf;
      skip_markup;
      inline_parsers;
      inline_tokens;
      wrappers;
      as_parser =
        lazy
          (List.fold_left Parser.with_wrapper
             (Parser.create (create_parse state))
             wrappers);
    }
  in
  state

let inline_parser ?before ?after name token =
  { inline_name = name; inline_before = before; inline_after = after; token }

let config ?(props = []) ?(define_nodes = []) ?(parse_block = [])
    ?(parse_inline = []) ?(remove = []) ?wrap () =
  Config { props; define_nodes; parse_block; parse_inline; remove; wrap }

let node ?(block = false) ?composite ?style ?(styles = []) name =
  let styles =
    match style with None -> styles | Some tags -> (name, tags) :: styles
  in
  { name; block_node = block; composite; styles }

let style_source styles =
  match Highlight.style_tags styles with
  | Ok source -> source
  | Error (Invalid_path path | Invalid_json_string path) ->
      invalid_arg ("Invalid Markdown highlight selector " ^ path)

let default_node_set =
  let module Tags = Highlight.Tags in
  let styles =
    Tags.
      [
        ("Blockquote/...", [ quote ]);
        ("HorizontalRule", [ content_separator ]);
        ("ATXHeading1/... SetextHeading1/...", [ heading1 ]);
        ("ATXHeading2/... SetextHeading2/...", [ heading2 ]);
        ("ATXHeading3/...", [ heading3 ]);
        ("ATXHeading4/...", [ heading4 ]);
        ("ATXHeading5/...", [ heading5 ]);
        ("ATXHeading6/...", [ heading6 ]);
        ("Comment CommentBlock", [ comment ]);
        ("Escape", [ escape ]);
        ("Entity", [ character ]);
        ("Emphasis/...", [ emphasis ]);
        ("StrongEmphasis/...", [ strong ]);
        ("Link/... Image/...", [ link ]);
        ("OrderedList/... BulletList/...", [ list ]);
        ("BlockQuote/...", [ quote ]);
        ("InlineCode CodeText", [ monospace ]);
        ("URL Autolink", [ url ]);
        ( "HeaderMark HardBreak QuoteMark ListMark LinkMark EmphasisMark \
           CodeMark",
          [ processing_instruction ] );
        ("CodeInfo LinkLabel", [ label_name ]);
        ("LinkTitle", [ string ]);
        ("Paragraph", [ content ]);
      ]
  in
  let nodes =
    Array.mapi
      (fun id name ->
        if id = 0 then Node_type.none
        else
          let props =
            if id >= Id.escape then []
            else
              let group =
                if Option.is_some (default_markup id) then "BlockContext"
                else "LeafBlock"
              in
              [
                Node_type.Binding
                  (Node_prop.bind Node_prop.group [ "Block"; group ]);
              ]
          in
          Node_type.define ~name ~props ~top:(id = Id.document) id)
      Id.names
  in
  Node_set.extend (Node_set.create nodes) [ style_source styles ]

let parser =
  make_parser default_node_set default_blocks default_interrupts
    (Array.init (Array.length Id.names) default_markup)
    (List.map (fun (name, parse) -> (name, Some parse)) Inline.defaults)
    []

let merge_config a b =
  let wrap =
    match (a.wrap, b.wrap) with
    | None, wrap | wrap, None -> wrap
    | Some outer, Some inner ->
        Some
          (fun partial input fragments ranges ->
            outer (inner partial input fragments ranges) input fragments ranges)
  in
  {
    props = a.props @ b.props;
    define_nodes = a.define_nodes @ b.define_nodes;
    parse_block = a.parse_block @ b.parse_block;
    parse_inline = a.parse_inline @ b.parse_inline;
    remove = a.remove @ b.remove;
    wrap;
  }

let rec resolve_config = function
  | Config c -> Some c
  | Extensions specs ->
      List.fold_right
        (fun spec rest ->
          match (resolve_config spec, rest) with
          | None, c | c, None -> c
          | Some a, Some b -> Some (merge_config a b))
        specs None

let with_node_specs p specs =
  if specs = [] then (p.node_set, p.skip_markup)
  else
    let id = ref (Array.length p.skip_markup) in
    let seen = Hashtbl.copy p.node_ids in
    let styles = ref [] and hooks = ref [] in
    let extra =
      List.filter_map
        (fun spec ->
          if Hashtbl.mem seen spec.name then None
          else
            let n = !id in
            incr id;
            Hashtbl.add seen spec.name n;
            styles := List.rev_append spec.styles !styles;
            hooks :=
              Option.map (fun f bl cx line -> f cx line bl.value) spec.composite
              :: !hooks;
            let groups =
              if Option.is_some spec.composite then [ "Block"; "BlockContext" ]
              else if spec.block_node then [ "Block"; "LeafBlock" ]
              else []
            in
            let props =
              if groups = [] then []
              else [ Node_type.Binding (Node_prop.bind Node_prop.group groups) ]
            in
            Some (Node_type.define ~name:spec.name ~props n))
        specs
    in
    let node_set =
      Node_set.create
        (Array.append (Node_set.types p.node_set) (Array.of_list extra))
    in
    let node_set =
      if !styles = [] then node_set
      else Node_set.extend node_set [ style_source (List.rev !styles) ]
    in
    (node_set, Array.append p.skip_markup (Array.of_list (List.rev !hooks)))

let insert_parser get_name entries ~before ~after item =
  let name = get_name item in
  let rec replace = function
    | [] -> None
    | entry :: rest ->
        if get_name entry = name then Some (item :: rest)
        else Option.map (List.cons entry) (replace rest)
  in
  let rec insert relative prefix = function
    | [] ->
        invalid_arg ("Position specified relative to unknown parser " ^ relative)
    | entry :: rest ->
        if get_name entry = relative then prefix entry rest
        else entry :: insert relative prefix rest
  in
  let rec before_last = function
    | ([] | [ _ ]) as entries -> item :: entries
    | entry :: rest -> entry :: before_last rest
  in
  match replace entries with
  | Some entries -> entries
  | None -> (
      match (before, after) with
      | Some relative, _ ->
          insert relative (fun entry rest -> item :: entry :: rest) entries
      | None, Some relative ->
          insert relative (fun entry rest -> entry :: item :: rest) entries
      | None, None -> before_last entries)

let configure p spec =
  match resolve_config spec with
  | None -> p
  | Some cfg ->
      let node_set, skip_markup = with_node_specs p cfg.define_nodes in
      let node_set =
        if cfg.props = [] then node_set else Node_set.extend node_set cfg.props
      in
      let removed name = List.mem name cfg.remove in
      let block_parsers =
        List.map
          (fun b ->
            if removed b.block_name then { b with eager = None; leaf = None }
            else b)
          p.block_parsers
      in
      let block_parsers =
        List.fold_left
          (fun entries b ->
            insert_parser
              (fun p -> p.block_name)
              entries ~before:b.block_before ~after:b.block_after b)
          block_parsers cfg.parse_block
      in
      let end_leaf =
        p.end_leaf @ List.filter_map (fun b -> b.interrupt) cfg.parse_block
      in
      let inline_parsers =
        List.map
          (fun (name, callback) ->
            (name, if removed name then None else callback))
          p.inline_parsers
      in
      let inline_parsers =
        List.fold_left
          (fun entries token ->
            insert_parser fst entries ~before:token.inline_before
              ~after:token.inline_after
              (token.inline_name, Some token.token))
          inline_parsers cfg.parse_inline
      in
      let wrappers =
        match cfg.wrap with None -> p.wrappers | Some w -> p.wrappers @ [ w ]
      in
      make_parser node_set block_parsers end_leaf skip_markup inline_parsers
        wrappers
