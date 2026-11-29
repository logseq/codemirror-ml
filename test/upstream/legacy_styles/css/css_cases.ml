open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Parser = Mode.Parser
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let metadata (type a) (key : a Key.t) (parser : _ Mode.t) : a option =
  let find (Data.Value (candidate, value)) : a option =
    match Key.equal key candidate with Some Refl -> Some value | None -> None
  in
  Option.bind parser.language_data (List.find_map find)

let tokenize (parser : _ Mode.t) state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:3 (Mode.text line) in
  let rec loop attempts acc =
    if Stream.eol stream then List.rev acc
    else if attempts = 10 then failwith ("Tokenizer made no progress on " ^ line)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      if stop > start then loop 0 ((stop, style) :: acc)
      else loop (attempts + 1) ((stop, style) :: acc)
  in
  if line = "" then parser.blank_line state 3;
  loop 0 []

let token_trace tokens =
  tokens
  |> List.map (fun (pos, style) ->
      Printf.sprintf "%d:%s" pos (Option.value ~default:"-" style))
  |> String.concat " "

let check_cases name (parser : _ Mode.t) lines =
  if parser.name <> name then failwith ("Incorrect parser name for " ^ name);
  let state = parser.start_state 3 in
  List.iter
    (fun (line, tokens, indents) ->
      let copy = parser.copy_state state in
      List.iter
        (fun state ->
          let actual = tokenize parser state line in
          if actual <> tokens then
            failwith
              (Printf.sprintf "%s %S\nexpected %s\nactual   %s" name line
                 (token_trace tokens) (token_trace actual));
          List.iter2
            (fun after expected ->
              if
                parser.indent state (Mode.text after) ~unit_width:3
                <> Some expected
              then
                failwith
                  (Printf.sprintf "%s indent after %S before %S" name line after))
            Oracle_cases.indent_inputs indents)
        [ state; copy ])
    lines

let check_comments line parser =
  let block = Some { Mode.open_ = "/*"; close = "*/" } in
  if metadata Mode.comment_tokens parser <> Some { Mode.line; block } then
    failwith "Incorrect comment metadata"

let eat stream literal =
  Option.is_some (Stream.eat stream (Stream.String (Mode.text literal)))

let custom =
  let open Css in
  let body stream state =
    if Stream.skip_to stream (Mode.text "%") then (
      ignore (Stream.next stream);
      set_tokenizer state None)
    else Stream.skip_to_end stream;
    Token (Some "special", String)
  in
  mk_css
    {
      default_config with
      name = "custom";
      inline = true;
      allow_nested = true;
      line_comment = Some "--";
      highlight_non_standard_property_keywords = false;
      document_types = [ "DIRECT" ];
      property_keywords = [ "custom"; "UPPER" ];
      non_standard_property_keywords = [ "unusual" ];
      color_keywords = [ "red" ];
      value_keywords = [ "value" ];
      token_hooks =
        [
          ( Char.code '?',
            fun stream _ ->
              if eat stream "?" then Token (Some "hook", Word) else Fallback );
          (Char.code '~', fun _ _ -> Style (Some "raw"));
          ( Char.code '%',
            fun _ state ->
              set_tokenizer state (Some body);
              Token (Some "special", String) );
        ];
    }

let check_metadata line parser =
  check_comments line parser;
  if metadata Mode.autocomplete parser <> Some Css.keywords.all then
    failwith "Incorrect autocomplete metadata";
  let indent_on_input = Option.get (metadata Mode.indent_on_input parser) in
  List.iter
    (fun (line, expected) ->
      if indent_on_input (Mode.text line) <> expected then
        failwith ("Incorrect indentOnInput for " ^ line))
    [
      ("}", true);
      (" \t}", true);
      ("\u{FEFF}}", true);
      (" } ", false);
      ("x}", false);
      ("{", false);
      ("}\n", false);
    ]

let digest words =
  let checksum = ref 0 in
  let add unit =
    checksum := ((!checksum * 31) + Char.code unit) land 0x3fffffff
  in
  List.iter
    (fun word ->
      String.iter add word;
      add '\n')
    words;
  (List.length words, !checksum)

let () =
  let { Css.properties; colors; fonts; values; all } = Css.keywords in
  if
    List.map digest [ properties; colors; fonts; values; all ]
    <> Oracle_cases.keywords
  then failwith "Incorrect exported CSS keywords";
  let modes =
    [
      ("css", Css.css, None);
      ("s_css", Css.s_css, Some "//");
      ("less", Css.less, Some "//");
      ("gss", Css.gss, None);
      ("custom", custom, Some "--");
    ]
  in
  List.iter
    (fun (export, (parser : _ Mode.t), line_comment) ->
      let empty = Stream.create ~tab_size:4 ~indent_unit:3 Mode.Text.empty in
      if
        parser.token empty (parser.start_state 3) <> Some "tag"
        || Stream.pos empty <> 0
      then failwith ("Incorrect direct empty-stream token for " ^ export);
      check_cases
        (if export = "s_css" then "scss" else export)
        parser
        (List.assoc export Oracle_cases.cases);
      check_metadata line_comment parser)
    modes
