(* Ported from @codemirror/language src/stream-parser.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module String_stream = Codemirror_ml_streamparser.String_stream
module Tokenizer = Codemirror_ml_streamparser.Stream_parser
module State = Codemirror_ml_state
module Text = State.Utf16
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Language = Codemirror_ml_language.Language
module Indent = Codemirror_ml_language.Indent
module Parse_context = Codemirror_ml_language.Parse_context
open Lezer_common

type token_error = Failed_to_advance

let read_token (parser : (_, _) Tokenizer.t) stream state =
  String_stream.set_start stream (String_stream.pos stream);
  let rec read remaining =
    let style = parser.token stream state in
    if String_stream.pos stream > String_stream.start stream then Ok style
    else if remaining = 1 then Error Failed_to_advance
    else read (remaining - 1)
  in
  read 10

let read_token_exn parser stream state =
  match read_token parser stream state with
  | Ok style -> style
  | Error Failed_to_advance ->
      failwith "Stream parser failed to advance stream."

module Token_table = struct
  module Names = Map.Make (String)
  module Parts = Set.Make (String)

  type part =
    | Tags of Highlight.Tag.t list
    | Modifier of (Highlight.Tag.t -> Highlight.Tag.t)

  let builtin =
    let open Highlight.Tags in
    let tags =
      [
        ("comment", comment);
        ("lineComment", line_comment);
        ("blockComment", block_comment);
        ("docComment", doc_comment);
        ("name", name);
        ("variableName", variable_name);
        ("typeName", type_name);
        ("tagName", tag_name);
        ("propertyName", property_name);
        ("attributeName", attribute_name);
        ("className", class_name);
        ("labelName", label_name);
        ("namespace", namespace);
        ("macroName", macro_name);
        ("literal", literal);
        ("string", string);
        ("docString", doc_string);
        ("character", character);
        ("attributeValue", attribute_value);
        ("number", number);
        ("integer", integer);
        ("float", float);
        ("bool", bool);
        ("regexp", regexp);
        ("escape", escape);
        ("color", color);
        ("url", url);
        ("keyword", keyword);
        ("self", self);
        ("null", null);
        ("atom", atom);
        ("unit", unit);
        ("modifier", modifier);
        ("operatorKeyword", operator_keyword);
        ("controlKeyword", control_keyword);
        ("definitionKeyword", definition_keyword);
        ("moduleKeyword", module_keyword);
        ("operator", operator);
        ("derefOperator", deref_operator);
        ("arithmeticOperator", arithmetic_operator);
        ("logicOperator", logic_operator);
        ("bitwiseOperator", bitwise_operator);
        ("compareOperator", compare_operator);
        ("updateOperator", update_operator);
        ("definitionOperator", definition_operator);
        ("typeOperator", type_operator);
        ("controlOperator", control_operator);
        ("punctuation", punctuation);
        ("separator", separator);
        ("bracket", bracket);
        ("angleBracket", angle_bracket);
        ("squareBracket", square_bracket);
        ("paren", paren);
        ("brace", brace);
        ("content", content);
        ("heading", heading);
        ("heading1", heading1);
        ("heading2", heading2);
        ("heading3", heading3);
        ("heading4", heading4);
        ("heading5", heading5);
        ("heading6", heading6);
        ("contentSeparator", content_separator);
        ("list", list);
        ("quote", quote);
        ("emphasis", emphasis);
        ("strong", strong);
        ("link", link);
        ("monospace", monospace);
        ("strikethrough", strikethrough);
        ("inserted", inserted);
        ("deleted", deleted);
        ("changed", changed);
        ("invalid", invalid);
        ("meta", meta);
        ("documentMeta", document_meta);
        ("annotation", annotation);
        ("processingInstruction", processing_instruction);
      ]
    and modifiers =
      [
        ("definition", definition);
        ("constant", constant);
        ("function", function_);
        ("standard", standard);
        ("local", local);
        ("special", special);
      ]
    in
    let tags = List.map (fun (name, tag) -> (name, Tags [ tag ])) tags in
    let modifiers =
      List.map (fun (name, apply) -> (name, Modifier apply)) modifiers
    in
    Names.of_list (tags @ modifiers)

  let warned = Atomic.make Parts.empty

  let rec warn part message =
    let before = Atomic.get warned in
    if not (Parts.mem part before) then
      if Atomic.compare_and_set warned before (Parts.add part before) then
        prerr_endline message
      else warn part message

  let tags_for extra style =
    let resolve_part found part =
      let value =
        match Names.find_opt part extra with
        | Some tags -> Some (Tags tags)
        | None -> Names.find_opt part builtin
      in
      match value with
      | None ->
          warn part ("Unknown highlighting tag " ^ part);
          found
      | Some (Modifier apply) ->
          if found = [] then (
            warn part ("Modifier " ^ part ^ " used at start of tag");
            found)
          else List.map apply found
      | Some (Tags tags) ->
          if found = [] then tags
          else (
            warn part ("Tag " ^ part ^ " used as modifier");
            found)
    in
    String.split_on_char ' ' style
    |> List.concat_map (fun group ->
        List.fold_left resolve_part [] (String.split_on_char '.' group))

  module Styles = Map.Make (struct
    type t = string * Highlight.Tag.t list * bool

    let compare (name_a, tags_a, bracket_a) (name_b, tags_b, bracket_b) =
      let by_name = String.compare name_a name_b in
      if by_name <> 0 then by_name
      else
        let by_bracket = Bool.compare bracket_a bracket_b in
        if by_bracket <> 0 then by_bracket
        else List.compare Highlight.Tag.compare tags_a tags_b
  end)

  type registry = {
    types : Node_type.t list;
    styles : int Styles.t;
    next_id : int;
  }

  let registry =
    Atomic.make
      { types = [ Node_type.none ]; styles = Styles.empty; next_id = 1 }

  let cached_set = Atomic.make (0, Node_set.create [| Node_type.none |])

  let rec node_set () =
    let registry = Atomic.get registry in
    let ((next_id, set) as before) = Atomic.get cached_set in
    if next_id >= registry.next_id then set
    else
      let set = Node_set.create (Array.of_list (List.rev registry.types)) in
      if Atomic.compare_and_set cached_set before (registry.next_id, set) then
        set
      else node_set ()

  let rec install ((name, _, _) as key) props =
    let before = Atomic.get registry in
    match Styles.find_opt key before.styles with
    | Some id -> id
    | None ->
        let id = before.next_id in
        let node = Node_type.define ~name ~props id in
        let after =
          {
            types = node :: before.types;
            styles = Styles.add key id before.styles;
            next_id = id + 1;
          }
        in
        if Atomic.compare_and_set registry before after then id
        else install key props

  let rec reserve_top_id () =
    let before = Atomic.get registry in
    let id = before.next_id in
    (* The actual Document type closes over its driver. Use an anonymous
       placeholder in the token set so it does not keep the driver alive. *)
    let after =
      {
        before with
        types = Node_type.define id :: before.types;
        next_id = id + 1;
      }
    in
    if Atomic.compare_and_set registry before after then id
    else reserve_top_id ()

  let create_type extra style ~name props =
    let bracket = props <> [] in
    match (if style = "" then [] else tags_for extra style) with
    | [] -> if bracket then install (name, [], true) props else 0
    | tags ->
        (match Highlight.style_tags [ (name, tags) ] with
        | Ok source ->
            install (name, tags, bracket) (Node_type.Source source :: props)
        | Error _ -> invalid_arg ("Invalid stream token type: " ^ name))

  let create_style extra style =
    let name = String.map (function ' ' -> '_' | c -> c) style in
    create_type extra style ~name []

  let aliases =
    [
      ("variable", "variableName");
      ("variable-2", "variableName.special");
      ("string-2", "string.special");
      ("def", "variableName.definition");
      ("tag", "tagName");
      ("attribute", "attributeName");
      ("type", "typeName");
      ("builtin", "variableName.standard");
      ("qualifier", "modifier");
      ("error", "invalid");
      ("header", "heading");
      ("property", "propertyName");
    ]
    |> List.fold_left
         (fun table (legacy, style) ->
           Names.add legacy (create_style Names.empty style) table)
         Names.empty

  type t = {
    extra : Highlight.Tag.t list Names.t;
    resolved : int Names.t Atomic.t;
  }

  let of_bindings entries =
    { extra = Names.of_list entries; resolved = Atomic.make aliases }

  let default = of_bindings []

  let rec resolve_cached table key create =
    let before = Atomic.get table.resolved in
    match Names.find_opt key before with
    | Some id -> id
    | None ->
        let id = create table.extra in
        if
          Atomic.compare_and_set table.resolved before
            (Names.add key id before)
        then id
        else resolve_cached table key create

  let resolve table style =
    resolve_cached table style (fun extra -> create_style extra style)

  let resolve_bracket table style code =
    let prop, name, opposite =
      match code with
      | 0x28 -> (Node_prop.closed_by, "StreamOpenParen", "StreamCloseParen")
      | 0x29 -> (Node_prop.opened_by, "StreamCloseParen", "StreamOpenParen")
      | 0x5b -> (Node_prop.closed_by, "StreamOpenSquare", "StreamCloseSquare")
      | 0x5d -> (Node_prop.opened_by, "StreamCloseSquare", "StreamOpenSquare")
      | 0x7b -> (Node_prop.closed_by, "StreamOpenBrace", "StreamCloseBrace")
      | 0x7d -> (Node_prop.opened_by, "StreamCloseBrace", "StreamOpenBrace")
      | _ -> invalid_arg "Expected a structural stream delimiter"
    in
    let key = name ^ "\x00" ^ style in
    resolve_cached table key (fun extra ->
      create_type extra style ~name
        [ Binding (Node_prop.bind prop [ opposite ]) ])
end

let chunk_size = 512
let max_distance_before_viewport = 100_000
let max_indent_scan_distance = 10_000
let max_line_length = 10_000

type 'state driver = {
  spec : ('state, Language.Data.t) Tokenizer.t;
  indent : 'state -> Text.t -> Indent.Tree_indent_context.t -> int option;
  state_after : (Node_prop.tree_scope, 'state) Node_prop.t;
  token_table : Token_table.t;
}

let rec find_state driver tree ~offset ~start_pos ~before =
  let end_pos = offset + Tree.length tree in
  let rec find_child index =
    if index >= 0 then
      match Tree.child tree index with
      | pos, Tree.Node child when offset + pos < before -> (
          match
            find_state driver child ~offset:(offset + pos) ~start_pos ~before
          with
          | None -> find_child (index - 1)
          | found -> found)
      | _ -> find_child (index - 1)
    else None
  in
  if offset >= start_pos && end_pos <= before then
    match Tree.prop tree driver.state_after with
    | Some state -> Some (driver.spec.copy_state state, end_pos)
    | None -> find_child (Tree.child_count tree - 1)
  else find_child (Tree.child_count tree - 1)

let rec cut_tree top tree ~from ~to_ ~inside =
  if inside && from <= 0 && to_ >= Tree.length tree then Some tree
  else
    let inside = inside || (from = 0 && Tree.node_type tree == top) in
    let rec cut_child index =
      if index < 0 then None
      else
        match Tree.child tree index with
        | pos, Tree.Node child when pos < to_ -> (
            match
              cut_tree top child ~from:(from - pos) ~to_:(to_ - pos) ~inside
            with
            | None -> None
            | Some inner when not inside -> Some inner
            | Some inner ->
                let children =
                  Array.init (index + 1) (fun i ->
                      if i = index then (pos, Tree.Node inner)
                      else Tree.child tree i)
                in
                Some
                  (Tree.make (Tree.node_type tree) children
                     ~length:(pos + Tree.length inner)))
        | _ -> cut_child (index - 1)
    in
    cut_child (Tree.child_count tree - 1)

let find_fragment_start driver top fragments ~from ~to_ ~unit_width =
  let rec find = function
    | [] -> (driver.spec.start_state unit_width, Tree.empty)
    | (f : Fragment.t) :: rest ->
        let lower = f.from + if f.open_start then 25 else 0 in
        let upper = f.to_ - if f.open_end then 25 else 0 in
        if lower <= from && from < upper then
          match
            find_state driver f.tree ~offset:(-f.offset) ~start_pos:from
              ~before:upper
          with
          | Some (state, pos) when pos <= to_ -> (
              match
                cut_tree top f.tree ~from:(from + f.offset)
                  ~to_:(pos + f.offset) ~inside:false
              with
              | Some tree -> (state, tree)
              | None -> find rest)
          | _ -> find rest
        else find rest
  in
  find fragments

type indent_frontier_cache = {
  mutable editor : State.Editor_state.t option;
  mutable frontier : int;
}

(* Melange does not expose Ephemeron. A single-entry cache still covers repeated
   indentation queries for one immutable editor state while keeping retention
   bounded to the most recent state. *)
let indent_frontiers =
  Domain.DLS.new_key (fun () -> { editor = None; frontier = 0 })

let without_leading_space text =
  let len = Text.length text in
  let rec skip pos =
    if pos < len && String_stream.is_whitespace_code_unit (Text.get text pos)
    then skip (pos + 1)
    else pos
  and eol pos =
    if pos = len then pos
    else
      match Text.get text pos with
      | 0x0a | 0x0d | 0x2028 | 0x2029 -> pos
      | _ -> eol (pos + 1)
  in
  let from = skip 0 in
  Text.sub text from (eol from - from)

let get_indent driver cx =
  let context = Indent.Tree_indent_context.context cx in
  let editor = Indent.Indent_context.state context in
  let unit_width = Indent.Indent_context.unit context in
  let pos = Indent.Tree_indent_context.pos cx in
  let node = Indent.Tree_indent_context.node cx in
  let from = Tree.Syntax_node.from node in
  let frontiers = Domain.DLS.get indent_frontiers in
  let override = Indent.Indent_context.indentation_override context in
  let frontier =
    match override with
    | None -> None
    | Some _ -> (
        match frontiers.editor with
        | Some cached when cached == editor
                           && frontiers.frontier >= pos - max_indent_scan_distance ->
            Some frontiers.frontier
        | _ -> None)
  in
  match Tree.Syntax_node.tree node with
  | None -> None
  | Some tree ->
      let state, start =
        match
          find_state driver tree ~offset:from ~start_pos:from
            ~before:(Option.value frontier ~default:pos)
        with
        | Some (state, checkpoint) -> (state, checkpoint + 1)
        | None -> (driver.spec.start_state unit_width, from)
      in
      if pos - start > max_indent_scan_distance then None
      else
        let tab_size = State.Editor_state.tab_size editor in
        let doc = State.Editor_state.doc editor in
        let rec replay start =
          if start < pos then (
            let line = State.Text.line_at doc start in
            let end_pos = min pos line.to_ in
            (if line.from = line.to_ then
               driver.spec.blank_line state unit_width
             else
               let override_indent =
                 Option.bind override (fun get ->
                     match get line.from with
                     | Some n when n >= 0 -> Some n
                     | _ -> None)
               in
               let stream =
                 String_stream.create ?override_indent ~tab_size
                   ~indent_unit:unit_width line.text
               in
               while String_stream.pos stream < end_pos - line.from do
                 ignore (read_token_exn driver.spec stream state)
               done);
            if end_pos < pos then replay (line.to_ + 1))
        in
        replay start;
        let line = Indent.Indent_context.line_at context pos in
        if Option.is_some override && Option.is_none frontier then begin
          frontiers.editor <- Some editor;
          frontiers.frontier <- line.from
        end;
        driver.indent state (without_leading_space line.text) cx

module Parse = struct
  type line_progress = {
    stream : String_stream.t;
    end_pos : int;
    mutable offset : int;
  }

  type 'state t = {
    driver : 'state driver;
    top : Node_type.t;
    input : Input.t;
    ranges : Range.t array;
    state : 'state;
    to_ : int;
    mutable parsed_pos : int;
    mutable stopped_at : int option;
    mutable chunks : (int * Tree.child) list;
    mutable chunk_start : int;
    mutable buffer : int array;
    mutable buffer_pos : int;
    mutable range_index : int;
    mutable pending_line : line_progress option;
  }

  let move_range_index parse =
    while parse.ranges.(parse.range_index).to_ < parse.parsed_pos do
      parse.range_index <- parse.range_index + 1
    done

  let line_after parse pos =
    let chunk = Input.chunk parse.input ~from:pos in
    let length = min (Text.length chunk) (parse.to_ - pos) in
    let rec scan i =
      if i = length || Text.get chunk i = 0x0a then i else scan (i + 1)
    in
    let length =
      if not (Input.line_chunks parse.input) then scan 0
      else if length = 1 && Text.get chunk 0 = 0x0a then 0
      else length
    in
    Text.sub chunk 0 length

  let next_line parse =
    let rec trim parts excess =
      if excess = 0 then parts
      else
        match parts with
        | [] -> []
        | part :: rest ->
            let length = Text.length part in
            if excess < length then Text.sub part 0 (length - excess) :: rest
            else trim rest (excess - length)
    in
    let rec join index parts length end_pos =
      let range_end = parse.ranges.(index).to_ in
      if range_end >= end_pos then (Text.concat (List.rev parts), end_pos)
      else
        let end_index = length - (end_pos - range_end) in
        let kept =
          if end_index < 0 then max 0 (length + end_index) else end_index
        in
        let parts = trim parts (length - kept) in
        let next = index + 1 in
        if next = Array.length parse.ranges then
          (Text.concat (List.rev parts), end_pos)
        else
          let from = parse.ranges.(next).from in
          let after = line_after parse from in
          let len = Text.length after in
          join next (after :: parts) (kept + len) (from + len)
    in
    let from = parse.parsed_pos in
    let line = line_after parse from in
    let length = Text.length line in
    if parse.ranges.(parse.range_index).to_ >= from + length then
      (line, from + length)
    else join parse.range_index [ line ] length (from + length)

  let rec skip_gaps_to parse position offset ~after =
    let range_end = parse.ranges.(parse.range_index).to_ in
    let absolute = position + offset in
    if if after then range_end > absolute else range_end >= absolute then offset
    else (
      parse.range_index <- parse.range_index + 1;
      let next = parse.ranges.(parse.range_index).from in
      skip_gaps_to parse position (offset + next - range_end) ~after)

  let add_token parse id from to_ =
    let pos = parse.buffer_pos in
    if pos = Array.length parse.buffer then (
      let buffer = Array.make (max 128 (pos * 2)) 0 in
      Array.blit parse.buffer 0 buffer 0 pos;
      parse.buffer <- buffer);
    parse.buffer.(pos) <- id;
    parse.buffer.(pos + 1) <- from;
    parse.buffer.(pos + 2) <- to_;
    parse.buffer.(pos + 3) <- 4;
    parse.buffer_pos <- pos + 4

  let emit_token ?(merge = true) parse id from to_ offset =
    let from, to_, offset =
      if Array.length parse.ranges = 1 then (from, to_, offset)
      else
        let start_offset = skip_gaps_to parse from offset ~after:true in
        let end_offset = skip_gaps_to parse to_ start_offset ~after:false in
        (from + start_offset, to_ + end_offset, end_offset)
    in
    let last = parse.buffer_pos - 4 in
    if
      merge && parse.driver.spec.merge_tokens && last >= 0
      && parse.buffer.(last) = id
      && parse.buffer.(last + 2) = from
    then parse.buffer.(last + 2) <- to_
    else add_token parse id from to_;
    offset

  let finish_chunk parse =
    let tree =
      Tree_build.build ~node_set:(Token_table.node_set ()) ~top_id:0
        ~start:parse.chunk_start
        ~length:(parse.parsed_pos - parse.chunk_start)
        ~max_buffer_length:chunk_size
        (Flat (Array.sub parse.buffer 0 parse.buffer_pos))
    in
    let tree =
      Tree.with_prop tree parse.driver.state_after
        (parse.driver.spec.copy_state parse.state)
    in
    parse.chunks <-
      (parse.chunk_start - parse.ranges.(0).from, Tree.Node tree)
      :: parse.chunks;
    parse.buffer_pos <- 0;
    parse.chunk_start <- parse.parsed_pos

  let parse_line parse ~tab_size ~unit_width =
    let spec = parse.driver.spec in
    let preserve_state = Option.is_some spec.token_ends_in_bracket in
    let progress =
      match parse.pending_line with
      | Some progress -> progress
      | None ->
          let line, end_pos = next_line parse in
          (* A partial line has no reusable state. Keep earlier whole lines
             in their own chunk if we may need to yield. *)
          if preserve_state && Text.length line > max_line_length
             && parse.chunk_start < parse.parsed_pos
          then finish_chunk parse;
          let stream =
            String_stream.create ~tab_size ~indent_unit:unit_width line
          in
          if String_stream.eol stream then spec.blank_line parse.state unit_width;
          { stream; end_pos; offset = 0 }
    in
    let stream = progress.stream in
    let line = String_stream.string stream in
    let limit = String_stream.pos stream + max_line_length in
    let rec tokenize offset =
      if String_stream.eol stream then true
      else
        let style = read_token_exn spec stream parse.state in
        let start = String_stream.start stream in
        let stop = String_stream.pos stream in
        let bracket =
          match spec.token_ends_in_bracket with
          | Some marked -> marked parse.state
          | None -> false
        in
        let emit_style first last offset =
          match style with
          | Some style when style <> "" && first < last ->
              emit_token parse (Token_table.resolve parse.driver.token_table style)
                (parse.parsed_pos + first) (parse.parsed_pos + last) offset
          | _ -> offset
        in
        let offset =
          if bracket then
            let at = stop - 1 in
            let offset = emit_style start at offset in
            let id =
              Token_table.resolve_bracket parse.driver.token_table
                (Option.value ~default:"" style) (Text.get line at)
            in
            emit_token ~merge:false parse id (parse.parsed_pos + at)
              (parse.parsed_pos + stop) offset
          else emit_style start stop offset
        in
        if preserve_state && stop > limit && not (String_stream.eol stream)
        then (
          progress.offset <- offset;
          false)
        else if preserve_state || start <= limit then tokenize offset
        else true
    in
    if tokenize progress.offset then (
      parse.pending_line <- None;
      parse.parsed_pos <- progress.end_pos;
      move_range_index parse;
      if parse.parsed_pos < parse.to_ then
        parse.parsed_pos <- parse.parsed_pos + 1;
      true)
    else (
      parse.pending_line <- Some progress;
      false)

  let finish parse =
    let children = Array.of_list (List.rev parse.chunks) in
    Partial_parse.Done
      (Tree_build.balance
         (Tree.make parse.top children
            ~length:(parse.parsed_pos - parse.ranges.(0).from)))

  let advance parse =
    let context = Parse_context.current () in
    let parse_end =
      min parse.to_ (Option.value parse.stopped_at ~default:parse.to_)
    in
    let chunk_end = min parse_end (parse.chunk_start + chunk_size) in
    let end_pos, tab_size, unit_width =
      match context with
      | None -> (chunk_end, 4, 2)
      | Some context ->
          let editor = Parse_context.state context in
          ( min chunk_end (Parse_context.viewport context).to_,
            State.Editor_state.tab_size editor,
            Indent.get_state_indent_unit editor )
    in
    let rec advance_lines () =
      parse.parsed_pos >= end_pos
      || (parse_line parse ~tab_size ~unit_width && advance_lines ())
    in
    if not (advance_lines ()) then Partial_parse.More
    else
      (if parse.chunk_start < parse.parsed_pos then finish_chunk parse;
       if parse.parsed_pos >= parse_end then finish parse
       else
         match context with
         | Some context
           when parse.parsed_pos >= (Parse_context.viewport context).to_ ->
             Parse_context.skip_until_in_view context
               (Range.make ~from:parse.parsed_pos ~to_:parse_end);
             finish parse
         | _ -> Partial_parse.More)

  let start driver top input fragments (ranges : Range.t list) =
    let ranges = Array.of_list ranges in
    let from = ranges.(0).from in
    let to_ = ranges.(Array.length ranges - 1).to_ in
    let context = Parse_context.current () in
    let unit_width =
      match context with
      | None -> 4
      | Some context ->
          Indent.get_state_indent_unit (Parse_context.state context)
    in
    let state, tree =
      find_fragment_start driver top fragments ~from ~to_ ~unit_width
    in
    let frontier = from + Tree.length tree in
    let state, parsed_pos =
      match context with
      | Some context ->
          let view_from = (Parse_context.viewport context).from in
          if
            Option.is_none driver.spec.token_ends_in_bracket
            && frontier < view_from - max_distance_before_viewport
            && Array.exists
                 (fun (range : Range.t) ->
                   range.from <= view_from && range.to_ >= view_from)
                 ranges
          then (
            let state = driver.spec.start_state unit_width in
            Parse_context.skip_until_in_view context
              (Range.make ~from:frontier ~to_:view_from);
            (state, view_from))
          else (state, frontier)
      | None -> (state, frontier)
    in
    let chunks = ref [] in
    for i = 0 to Tree.child_count tree - 1 do
      chunks := Tree.child tree i :: !chunks
    done;
    let parse =
      {
        driver;
        top;
        input;
        ranges;
        state;
        to_;
        parsed_pos;
        stopped_at = None;
        chunks = !chunks;
        chunk_start = frontier;
        buffer = [||];
        buffer_pos = 0;
        range_index = 0;
        pending_line = None;
      }
    in
    move_range_index parse;
    Partial_parse.create
      ~advance:(fun () -> advance parse)
      ~parsed_pos:(fun () -> parse.parsed_pos)
      ~stop_at:(fun pos -> parse.stopped_at <- Some pos)
end

let define ?token_table ?indent spec =
  let base = spec.Tokenizer.language_data in
  let base =
    if Option.is_none spec.token_ends_in_bracket then base
    else
      Some
        (Language.Data.set Language.Data.bracket_matching_structural_only true
           (Option.value base ~default:Language.Data.empty))
  in
  let data =
    Language.define_language_facet ?base ()
  in
  let indent =
    match indent with
    | Some indent -> indent
    | None ->
        fun state text cx ->
          let context = Indent.Tree_indent_context.context cx in
          spec.indent state text
            ~unit_width:(Indent.Indent_context.unit context)
  in
  let driver =
    {
      spec;
      indent;
      state_after = Node_prop.create_tree ();
      token_table =
        Option.fold ~none:Token_table.default ~some:Token_table.of_bindings
          token_table;
    }
  in
  let top =
    Node_type.define ~name:"Document" ~top:true
      ~props:
        [
          Binding (Node_prop.bind Language.language_data_prop data);
          Binding (Node_prop.bind Indent.indent_node_prop (get_indent driver));
        ]
      (Token_table.reserve_top_id ())
  in
  Language.create ~name:spec.name ~allows_nesting:false data
    (Parser.create (Parse.start driver top))

let define_legacy spec =
  let language_data =
    Option.map Language.Data.of_values spec.Tokenizer.language_data
  in
  define { spec with Tokenizer.language_data }
