(* The HTML overlay follows @codemirror/lang-jinja 6.0.1, src/jinja.ts,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c. See LICENSE. *)

open Lezer_common
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Ruby_mode = Codemirror_ml_legacy_modes.Ruby
module Stream = Codemirror_ml_streamparser.String_stream
module Text = Input.Text

let node name id tags =
  let props =
    match tags with
    | [] -> []
    | _ -> (
        match Highlight.style_tags [ (name, tags) ] with
        | Ok source -> [ Node_type.Source source ]
        | Error _ -> invalid_arg ("Invalid template highlight node: " ^ name))
  in
  Node_type.define ~name ~props id

let tag = node "Tag" 1 [ Highlight.Tags.tag_name ]
let attribute = node "Attribute" 2 [ Highlight.Tags.attribute_name ]
let keyword = node "Keyword" 3 [ Highlight.Tags.keyword ]
let marker = node "Marker" 4 [ Highlight.Tags.operator ]
let comment = node "Comment" 5 [ Highlight.Tags.comment ]
let html_text = node "HtmlText" 6 []
let line_type = node "Line" 7 []
let comment_region = node "CommentRegion" 8 []
let text_region = node "TextRegion" 9 []
let html_region = node "HtmlRegion" 10 []
let ruby_region = node "RubyRegion" 11 []
let javascript_region = node "JavaScriptRegion" 12 []
let css_region = node "CSSRegion" 13 []
let markdown_region = node "MarkdownRegion" 14 []
let markdown_text = node "MarkdownText" 15 []
let scss_region = node "SCSSRegion" 16 []
let scss_text = node "SCSSText" 17 []

let ruby_types =
  let open Highlight.Tags in
  [
    ("atom", "RubyAtom", atom);
    ("comment", "RubyComment", comment);
    ("def", "RubyDefinition", definition variable_name);
    ("keyword", "RubyKeyword", keyword);
    ("number", "RubyNumber", number);
    ("operator", "RubyOperator", operator);
    ("property", "RubyProperty", property_name);
    ("propertyName", "RubyInstanceVariable", property_name);
    ("string", "RubyString", string);
    ("string.special", "RubyRegexp", regexp);
    ("tag", "RubyConstant", type_name);
    ("variable", "RubyVariable", variable_name);
    ("variableName.special", "RubyGlobal", special variable_name);
  ]
  |> List.mapi (fun i (style, name, tag) -> (style, node name (20 + i) [ tag ]))

type mark = Tag | Attribute | Keyword | Marker | Comment
type body = Comments | Text | Html | Ruby | Javascript | Css | Markdown | Scss
type action = Finish | Indented of body | Following_text of int | Ruby_line
type ruby = { state : Ruby_mode.state; mutable closes : char list }
type ruby_group = { ruby : ruby; closing : char }
type group =
  | Ruby_group of ruby_group
  | Attribute_group of { closing : char; splats : bool }

type line = {
  text : Text.t;
  limit : int;
  width : int;
  mutable cursor : int;
  mutable nodes : (int * Tree.child) list;
  mutable group : group option;
}

let code line at =
  if at >= 0 && at < line.limit then Text.get line.text at else -1

let at line index ch = code line index = Char.code ch
let peek ?(offset = 0) line ch = at line (line.cursor + offset) ch
let at_end line = line.cursor >= line.limit

let starts line prefix =
  let rec matches i =
    i = String.length prefix
    || (at line (line.cursor + i) prefix.[i] && matches (i + 1))
  in
  matches 0

let skip line count = line.cursor <- min line.limit (line.cursor + count)

let emit line type_ to_ =
  let length = to_ - line.cursor in
  if length > 0 then
    line.nodes <-
      (line.cursor, Tree.Node (Tree.make type_ [||] ~length)) :: line.nodes;
  line.cursor <- to_

let mark_type = function
  | Tag -> tag
  | Attribute -> attribute
  | Keyword -> keyword
  | Marker -> marker
  | Comment -> comment

let mark line style count =
  emit line (mark_type style) (min line.limit (line.cursor + count))

let rest line style = mark line style (line.limit - line.cursor)
let is_space = function 32 | 9 -> true | _ -> false

let rec next_nonspace line i =
  if is_space (code line i) then next_nonspace line (i + 1) else i

let spaces line = line.cursor <- next_nonspace line line.cursor

let is_letter ch =
  ch = 95 || (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122) || ch >= 0x80

let is_name ch = is_letter ch || (ch >= 48 && ch <= 57) || ch = 45

let name_length ?(namespace = true) line ~offset =
  let first = line.cursor + offset in
  let rec finish i =
    if
      is_name (code line i)
      || (namespace && at line i ':' && is_letter (code line (i + 1)))
    then finish (i + 1)
    else i - first
  in
  if is_letter (code line first) then finish (first + 1) else 0

let name line ~offset ~length =
  let from = line.cursor + offset in
  Text.slice line.text ~from ~to_:(from + length) |> Text.to_wtf8

let rec selectors line =
  if peek line '.' || peek line '#' then
    let size = name_length ~namespace:false line ~offset:1 in
    if size > 0 then (
      mark line Attribute (size + 1);
      selectors line)

let ruby_mode = Ruby_mode.ruby
let tab_size = 4
let fresh_ruby () = { state = ruby_mode.start_state 2; closes = [] }

let closer = function
  | 40 -> Some ')'
  | 91 -> Some ']'
  | 123 -> Some '}'
  | _ -> None

let ruby_tokens ruby stop line =
  let stream = Stream.create ~tab_size ~indent_unit:2 line.text in
  Stream.set_pos stream line.cursor;
  let rec loop continued =
    let from = line.cursor in
    let unit = code line from in
    if unit >= 0 then (
      Stream.set_start stream from;
      let style = ruby_mode.token stream ruby.state in
      let to_ = min line.limit (max (from + 1) (Stream.pos stream)) in
      (* Check a delimiter after lexical classification so a brace that ends
         an interpolation inside a Ruby string stays with the string. *)
      if style <> None || ruby.closes <> [] || not (stop unit) then (
        if to_ > Stream.pos stream then Stream.set_pos stream to_;
        (match style with
        | None when to_ = from + 1 -> (
            match (closer unit, ruby.closes) with
            | Some close, _ -> ruby.closes <- close :: ruby.closes
            | None, close :: tail when Char.code close = unit ->
                ruby.closes <- tail
            | _ -> ())
        | _ -> ());
        (match Option.bind style (fun key -> List.assoc_opt key ruby_types) with
        | Some type_ -> emit line type_ to_
        | None -> line.cursor <- to_);
        let continued =
          if (style = None && is_space unit) || style = Some "comment" then
            continued
          else
            style = None
            && to_ = from + 1
            && (unit = Char.code ',' || unit = Char.code '\\')
        in
        loop continued)
      else continued)
    else continued
  in
  loop false

let resume_ruby_group ~multiline group line =
  ignore (ruby_tokens group.ruby (( = ) (Char.code group.closing)) line);
  if peek line group.closing then mark line Marker 1
  else if multiline then line.group <- Some (Ruby_group group)

let ruby_group ?(multiline = false) line ~closing =
  mark line Marker 1;
  resume_ruby_group ~multiline { ruby = fresh_ruby (); closing } line

let ruby_value line = ignore (ruby_tokens (fresh_ruby ()) is_space line)

let rec scan_attributes ~splats line closing =
  spaces line;
  if at_end line then
    line.group <- Option.map (fun closing -> Attribute_group { closing; splats }) closing
  else
    let size = name_length line ~offset:0 in
    let equal = next_nonspace line (line.cursor + size) in
    let value () =
      let stop unit =
        is_space unit
        || unit = Char.code ','
        || Option.exists (fun close -> Char.code close = unit) closing
      in
      ignore (ruby_tokens (fresh_ruby ()) stop line)
    in
    match closing with
    | Some close when peek line close -> mark line Marker 1
    | _ when size > 0 && at line equal '=' ->
        mark line Attribute size;
        spaces line;
        mark line Marker (if starts line "==" then 2 else 1);
        spaces line;
        value ();
        scan_attributes ~splats line closing
    | _ when splats && peek line '*' ->
        mark line Marker 1;
        (match closing with
        | None -> ruby_value line
        | Some _ -> value ());
        scan_attributes ~splats line closing
    | Some _ when size > 0 ->
        mark line Attribute size;
        scan_attributes ~splats line closing
    | Some _ ->
        skip line 1;
        scan_attributes ~splats line closing
    | None -> ()

let attributes ~bare line =
  if bare then spaces line;
  let rec wrappers () =
    match closer (code line line.cursor) with
    | Some close ->
        if close = '}' && not bare then
          ruby_group ~multiline:true line ~closing:close
        else (
          mark line Marker 1;
          scan_attributes ~splats:bare line (Some close));
        if not bare && Option.is_none line.group then wrappers ()
    | None -> if bare then scan_attributes ~splats:true line None
  in
  wrappers ()

let html line =
  let rec seek i =
    match code line i with
    | -1 -> emit line html_text line.width
    | 92 when i + 1 < line.limit -> seek (i + 2)
    | 35 when at line (i + 1) '{' ->
        emit line html_text i;
        mark line Marker 1;
        ruby_group line ~closing:'}';
        seek line.cursor
    | _ -> seek (i + 1)
  in
  seek line.cursor

type region = {
  body : body;
  min_indent : int;
  mutable content_indent : int option;
  mutable from : int;
  mutable to_ : int;
  mutable children : (int * Tree.child) list;
  ruby : ruby option;
}

let region_type = function
  | Comments -> comment_region
  | Text -> text_region
  | Html -> html_region
  | Ruby -> ruby_region
  | Javascript -> javascript_region
  | Css -> css_region
  | Markdown -> markdown_region
  | Scss -> scss_region

let next_column line index width =
  if at line index '\t' then width + tab_size - (width mod tab_size)
  else width + 1

let column line =
  let rec columns i width =
    if i = line.cursor then width
    else columns (i + 1) (next_column line i width)
  in
  columns 0 0

let filter_line type_ line body ~depth ~blank =
  if not blank then (
    let indent =
      match body.content_indent with
      | Some indent -> indent
      | None ->
          body.content_indent <- Some depth;
          depth
    in
    let rec offset i width =
      if width >= indent then i
      else offset (i + 1) (next_column line i width)
    in
    line.cursor <- offset 0 0);
  (* Keep line breaks in the overlay and omit only the template indentation. *)
  emit line type_ line.width

let read_line input from limit =
  let rec find from =
    if from >= limit then limit
    else
      let chunk = Input.chunk input ~from in
      let length = min (limit - from) (Text.length chunk) in
      let rec scan i =
        if i = length then find (from + length)
        else if Text.get chunk i = 10 || Text.get chunk i = 13 then from + i
        else scan (i + 1)
      in
      scan 0
  in
  let ending = find from in
  let after =
    if ending = limit then limit
    else if ending + 1 < limit then
      let pair = Input.read input ~from:ending ~to_:(ending + 2) in
      if Text.get pair 0 = 13 && Text.get pair 1 = 10 then ending + 2
      else ending + 1
    else ending + 1
  in
  ( {
      text = Input.read input ~from ~to_:ending;
      limit = ending - from;
      width = after - from;
      cursor = 0;
      nodes = [];
      group = None;
    },
    after )

let run_ruby line ruby = ruby_tokens ruby (fun _ -> false) line

let parser root rule after_group =
  Parser.create (fun input _fragments ranges ->
      let first =
        match ranges with
        | range :: _ -> range
        | [] -> Range.make ~from:0 ~to_:0
      in
      let origin = first.Range.from in
      let ranges = ref ranges and cursor = ref origin in
      let ceiling = ref (Input.length input) and finished = ref None in
      let nodes = ref [] and region = ref None and pending = ref None in
      let group = ref None in
      let tree type_ children length =
        Tree.make type_ (Array.of_list (List.rev children)) ~length
      in
      let close_region () =
        Option.iter
          (fun body ->
            if body.to_ > body.from then
              nodes :=
                ( body.from - origin,
                  Tree.Node
                    (tree (region_type body.body) body.children
                       (body.to_ - body.from)) )
                :: !nodes)
          !region;
        region := None
      in
      let parse_line from after line =
        spaces line;
        let depth = column line in
        let blank = line.cursor = line.limit in
        (match !region with
        | Some body
          when (not blank)
               && depth < Option.value ~default:body.min_indent body.content_indent ->
            close_region ()
        | _ -> ());
        let line_node () = Tree.Node (tree line_type line.nodes line.width) in
        match !region with
        | Some body ->
            (* A nested parser starts at the first included source position. *)
            if body.children = [] then body.from <- from;
            (if body.body = Markdown then
               filter_line markdown_text line body ~depth ~blank
             else if body.body = Scss then
               filter_line scss_text line body ~depth ~blank
             else if blank then
               Option.iter
                 (fun ruby -> ruby_mode.blank_line ruby.state 2)
                 body.ruby
             else
               match (body.body, body.ruby) with
               | Comments, _ -> rest line Comment
               | Html, _ ->
                   line.cursor <- 0;
                   html line
               | Ruby, Some ruby ->
                   line.cursor <- 0;
                   ignore (run_ruby line ruby)
               | _ -> ());
            body.children <- (from - body.from, line_node ()) :: body.children;
            body.to_ <- after
        | None ->
            let action =
              match (!group, !pending) with
              | Some active, _ ->
                  line.cursor <- 0;
                  (match active with
                  | Ruby_group group -> resume_ruby_group ~multiline:true group line
                  | Attribute_group { closing; splats } ->
                      scan_attributes ~splats line (Some closing));
                  if line.group = None then after_group line else Finish
              | None, _ when blank -> Finish
              | None, Some _ -> Ruby_line
              | None, None -> rule line
            in
            group := line.group;
            let open_region body min_indent =
              let ruby = if body = Ruby then Some (fresh_ruby ()) else None in
              region :=
                Some
                  {
                    body;
                    min_indent;
                    content_indent = None;
                    from = after;
                    to_ = after;
                    children = [];
                    ruby;
                  }
            in
            (match action with
            | Indented body -> open_region body (depth + 1)
            | Following_text start -> open_region Html (max (depth + 1) start)
            | Ruby_line ->
                let ruby =
                  match !pending with
                  | Some ruby -> ruby
                  | None -> fresh_ruby ()
                in
                let continued = run_ruby line ruby in
                pending :=
                  if continued || ruby.closes <> [] then Some ruby else None
            | Finish -> ());
            nodes := (from - origin, line_node ()) :: !nodes
      in
      let done_ () =
        close_region ();
        let result = tree root !nodes (!cursor - origin) in
        finished := Some result;
        Partial_parse.Done result
      in
      let rec advance () =
        match (!finished, !ranges) with
        | Some result, _ -> Partial_parse.Done result
        | None, _ when !cursor >= !ceiling -> done_ ()
        | None, [] -> done_ ()
        | None, range :: tail when !cursor >= range.Range.to_ -> (
            (* Markdown fences can omit a margin between included lines. *)
            ranges := tail;
            match tail with
            | next :: _ when next.Range.from < !ceiling ->
                cursor := next.from;
                advance ()
            | _ -> done_ ())
        | None, range :: _ ->
            let from = !cursor in
            let line, after = read_line input from range.Range.to_ in
            parse_line from after line;
            cursor := after;
            Partial_parse.More
      in
      Partial_parse.create ~advance
        ~parsed_pos:(fun () -> !cursor)
        ~stop_at:(fun stop -> ceiling := stop))

let language ?(after_group = fun _ -> Finish) ~name ~comment rule =
  let comment_tokens : Language.Data.comment_tokens =
    { line = Some (Text.of_utf8 comment); block = None }
  in
  let data =
    Language.define_language_facet
      ~base:
        (Language.Data.set Language.Data.comment_tokens comment_tokens
           Language.Data.empty)
      ()
  in
  let root =
    Node_type.define ~name ~top:true
      ~props:
        [ Node_type.Binding (Node_prop.bind Language.language_data_prop data) ]
      0
  in
  Language.create ~name data (parser root rule after_group)

let default_html = lazy (Codemirror_ml_lang_html.html ())

let javascript_parser =
  Language.Lr_language.language
    Codemirror_ml_lang_javascript.javascript_language
  |> Language.parser

let css_parser =
  Language.Lr_language.language Codemirror_ml_lang_css.css_language
  |> Language.parser

let scss_parser =
  let data =
    Language.Data.set Language.Data.comment_tokens
      { line = Some (Text.of_utf8 "//")
      ; block = Some { opening = Text.of_utf8 "/*"; closing = Text.of_utf8 "*/" }
      }
      Language.Data.empty
  in
  (* Keep SCSS comment syntax without the standalone brace reindentation,
     which can move the input outside the filter margin. *)
  Lezer_sass.parser
  |> Language.Lr_language.define ~name:"scss" ~language_data:data
  |> Language.Lr_language.language
  |> Language.parser

let with_html ?code_languages template base =
  let base =
    match base with Some base -> base | None -> Lazy.force default_html
  in
  let parser = Language.parser (Language.Support.language base) in
  let overlay node =
    if Syntax_node.node_type node == html_text then Mix.Include else Mix.Skip
  in
  let markdown_parser =
    lazy
      (Codemirror_ml_lang_markdown.markdown ?code_languages ()
      |> Language.Support.language |> Language.parser)
  in
  let filter_overlay type_ node =
    if Syntax_node.node_type node == type_ then Mix.Include else Mix.Skip
  in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        let type_ = Syntax_node.node_type node in
        if Node_type.is_top type_ then
          Some { Mix.parser; overlay = Some (Mix.Predicate overlay); bracketed = false }
        else if type_ == javascript_region then
          Some { Mix.parser = javascript_parser; overlay = None; bracketed = false }
        else if type_ == css_region then
          Some { Mix.parser = css_parser; overlay = None; bracketed = false }
        else if type_ == markdown_region then
          Some { Mix.parser = Lazy.force markdown_parser;
                 overlay = Some (Mix.Predicate (filter_overlay markdown_text));
                 bracketed = false }
        else if type_ == scss_region then
          Some { Mix.parser = scss_parser;
                 overlay = Some (Mix.Predicate (filter_overlay scss_text));
                 bracketed = false }
        else None)
  in
  let mixed = Parser.with_wrapper (Language.parser template) wrap in
  Language.Support.create
    ~support:(Language.Support.support base)
    (Language.create ~name:(Language.name template) (Language.data template)
       mixed)
