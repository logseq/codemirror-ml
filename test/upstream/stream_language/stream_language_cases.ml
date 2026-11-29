(* Behavioral assertions from @codemirror/language test/test-stream-parser.ts
   and test/test-syntax.ts at 21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Language = Codemirror_ml_language.Stream_language
module Indent = Codemirror_ml_language.Indent
module Parser = Codemirror_ml_streamparser.Stream_parser
module Stream = Codemirror_ml_streamparser.String_stream
module State = Codemirror_ml_state
module Editor = State.Editor_state
module Mode = Codemirror_ml_legacy_modes.Mode

let text = State.Utf16.of_utf8
let doc value = State.Text.of_string (text value)

let check name expected actual =
  if actual <> expected then failwith name

let start_states = ref 0

let reference_parser =
  let ascii predicate value =
    let code = Stream.Text.get value 0 in
    code < 128 && predicate (Char.chr code)
  in
  let digit ch = ch >= '0' && ch <= '9' in
  let word ch =
    digit ch || ch >= 'a' && ch <= 'z' || ch >= 'A' && ch <= 'Z' || ch = '_'
  in
  let words = List.map text [ "if"; "else"; "return" ] in
  let slash_slash = text "//" and quote = text "\"" in
  let tokenizer stream count =
    if Stream.eat_space stream then None
    else (
      incr count;
      if Stream.match_string stream slash_slash then (
        Stream.skip_to_end stream;
        Some "lineComment")
      else if Stream.match_string ~consume:false stream quote then (
        ignore (Stream.next stream);
        if Stream.skip_to stream quote then (
          ignore (Stream.next stream);
          Some "string")
        else Some "invalid")
      else if Stream.eat_while stream (Predicate (ascii digit)) then Some "number"
      else if Stream.eat_while stream (Predicate (ascii word)) then
        if List.exists (Stream.Text.equal (Stream.current stream)) words then
          Some "keyword"
        else Some "variableName"
      else
        match Stream.next stream with
        | Some ch when ascii (String.contains "();{}") ch -> Some "punctuation"
        | _ -> Some "invalid")
  in
  Parser.create
    ~start_state:(fun _ -> incr start_states; ref 0)
    ~copy_state:(fun count -> ref !count)
    ~indent:(fun count _ ~unit_width:_ -> Some !count)
    tokenizer

let styles lang doc =
  Language.parse lang doc |> Result.get_ok |> Language.tokens |> List.of_seq

let parse_content () =
  let lang = Language.define reference_parser in
  let tokens = styles lang (doc "if (x) return 500") in
  check "can parse content"
    [ (0, 2, "keyword"); (3, 4, "punctuation"); (4, 5, "variableName");
      (5, 6, "punctuation"); (7, 13, "keyword"); (14, 17, "number") ]
    (List.map (fun (tok : Language.token) -> (tok.from, tok.to_, tok.style)) tokens)

let repeat n value = String.concat "" (List.init n (fun _ -> value))
let editor lang value =
  Editor.create ~doc:(State.Change_set.String (text value))
    ~extensions:(Language.extension lang) ()

let state_reuse () =
  let lang = Language.define reference_parser in
  let state =
    editor lang
      (repeat 100 "// filler content\nif (a) foo()\nelse if (b) bar()\nelse quux()\n\n")
  in
  let original = Language.parsed lang state |> Option.get |> Result.get_ok in
  start_states := 0;
  let changes = State.Change_set.Edit { from = 5000; to_ = Some 5001; insert = None } in
  let state = State.Transaction.state (Editor.update state [State.Transaction.spec ~changes ()]) in
  let updated = Language.parsed lang state |> Option.get |> Result.get_ok in
  check "can reuse state on updates" 0 !start_states;
  check "old tree remains usable" (Ok (Some 1)) (Language.indent original 18);
  check "new tree has its own final state" (Language.indent original 1000)
    (Language.indent updated 1000)

let find_indent_state () =
  let lang = Language.define reference_parser in
  let state = editor lang (repeat 200 "\"abcdefg\"\n") in
  let parsed = Language.parsed lang state |> Option.get |> Result.get_ok in
  List.iter
    (fun pos -> check "can find the correct parse state for indentation"
      (Ok (Some (pos / 10))) (Language.indent parsed pos))
    [0; 10; 100; 1000]

let viewport_parsing () =
  let lang = Language.define reference_parser in
  let line =
    "1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0\n"
  in
  let initial = editor lang (repeat 100 line) in
  let set_viewport state from to_ =
    let update = State.State_effect.of_ Language.set_viewport { from; to_ } in
    State.Transaction.state (Editor.update state [State.Transaction.spec ~effects:[update] ()])
  in
  let insert state from value =
    let changes = State.Change_set.Edit
      { from; to_ = None; insert = Some (State.Change_set.String (text value)) } in
    State.Transaction.state (Editor.update state [State.Transaction.spec ~changes ()])
  in
  let all state =
    Language.parsed lang state |> Option.get |> Result.get_ok
    |> Language.tokens |> List.of_seq
  in
  let style_at position tokens =
    List.find_map (fun (token : Language.token) ->
      if token.from <= position && position < token.to_ then Some token.style else None)
      tokens
  in
  let state = insert (set_viewport initial 4000 8000) 3000 (repeat 10_000 line) in
  let tokens = all state in
  check "viewport skips the distant gap" None (style_at 10_000 tokens);
  check "viewport restarts at the mapped position" (Some "number") (style_at 805_000 tokens);
  let count = List.length tokens + 1 in
  check "viewport bounds the tree size" true (count > 2000 && count < 4000);
  let tokens = all (insert (set_viewport state 4000 8000) 100_000 "?") in
  check "parse resumes when a gap becomes visible" (Some "number") (style_at 5000 tokens);
  check "parse still stops at the viewport" None (style_at 50_000 tokens);
  let tokens = all (insert (set_viewport initial 0 4000) 5000 (repeat 100 line)) in
  check "editing beyond the viewport preserves earlier tokens" (Some "number") (style_at 2000 tokens);
  check "editing beyond the viewport leaves later input unparsed" None (style_at 6000 tokens)

let supports_gaps () =
  let language = Language.define reference_parser in
  let input = doc "1 50 xxx\nxxx\nxxx 60\n70 xxx80xxx 9xxx0" in
  let ranges = List.map (fun (from, to_) : Language.range -> { from; to_ })
    [0, 5; 16, 23; 26, 28; 31, 33; 36, 37] in
  let tokens = Language.parse_ranges language input ranges |> Result.get_ok |> List.of_seq in
  check "all six ranged tokens are numbers" (List.init 6 (fun _ -> "number"))
    (List.map (fun (token : Language.token) -> token.style) tokens);
  List.iter (fun (position, range) ->
      let token = List.find (fun (token : Language.token) ->
          token.from <= position && position < token.to_) tokens in
      check "ranged token preserves source coordinates" range (token.from, token.to_))
    [17, (17,19); 20, (20,22); 26, (26,28); 32, (32,37)]

let indent_facets () =
  let with_unit value other =
    Editor.create ~extensions:(State.Extension.group
      [State.Facet.of_ Indent.unit_facet (text value); other]) ()
  in
  let tab_size = State.Facet.of_ Editor.tab_size_facet 8 in
  let spaces = with_unit "   " State.Extension.empty in
  let tabs = with_unit "\t" tab_size in
  let ideographic = with_unit "　" State.Extension.empty in
  let default = Editor.create () in
  let actual = List.map (fun (state, columns) ->
      (Indent.state_indent_unit state,
       Indent.state_indent_string state ~columns |> State.Utf16.to_utf8))
      [default, 4; spaces, 4; tabs, 16; ideographic, 2] in
  check "tracks indent units" [2, "    "; 3, "    "; 8, "\t\t"; 1, "　　"] actual;
  List.iter (fun invalid ->
    match with_unit invalid State.Extension.empty with
    | exception Indent.Invalid_unit raw ->
        check "retains invalid input" invalid (State.Utf16.to_utf8 raw)
    | _ -> failwith "errors for bad indent units"
  ) [""; "\t "; "hello"]

let metadata_and_tab_width () =
  let mk language_data =
    Language.define
      (Parser.create ~language_data ~start_state:(fun width -> ref width)
        ~copy_state:(fun width -> ref !width)
        ~indent:(fun width _ ~unit_width:_ -> Some !width)
        (fun stream _ -> Stream.skip_to_end stream; None))
  in
  let opening = Mode.regexp "^\\s*[{}]$" in
  let main = mk (Mode.data ~line:"#" ~indent_on_input:(Mode.test opening) []) in
  let alternative = mk (Mode.data ~line:"//" []) in
  let data = State.Facet.of_ (Language.data main) (Mode.data ~line:";" []) in
  let tab = State.Facet.of_ Editor.tab_size_facet 8 in
  let indent = State.Facet.of_ Indent.unit_facet (text "\t") in
  let state = Editor.create ~doc:(State.Change_set.String (text "x"))
    ~extensions:(State.Extension.group
      [Language.extension main; Language.extension alternative; tab; indent; data]) () in
  let comments = Editor.language_data_at state Mode.comment_tokens 0 in
  check "per-language contributions precede active defaults" [Some ";"; Some "#"]
    (List.map (fun (entry : Mode.comment_tokens) -> entry.line) comments);
  check "inactive languages do not parse" None (Language.parsed alternative state);
  let electric = Editor.language_data_at state Indent.on_input 0 in
  check "indent-on-input uses the shared key" [true; false]
    (List.concat_map (fun matches -> [matches (text "\t}"); matches (text "x}")]) electric);
  let parsed = Language.parsed main state |> Option.get |> Result.get_ok in
  check "startState receives the measured indent unit" (Ok (Some 8)) (Language.indent parsed 1)

let utf16_progress_and_blank_lines () =
  let parser =
    Parser.create ~start_state:(fun _ -> ref 0) ~copy_state:(fun n -> ref !n)
      ~blank_line:(fun n _ -> incr n)
      ~indent:(fun n _ ~unit_width:_ -> Some !n)
      (fun stream _ -> ignore (Stream.next stream); Some "atom")
  in
  let input = State.Text.of_lines [State.Utf16.of_code_units [|0xd800; 0xdc00; 0xdc01|];
    State.Utf16.empty; text "a"] in
  let lang = Language.define parser in
  let parsed = Language.parse lang input |> Result.get_ok in
  let coordinates = Language.tokens parsed |> Seq.map (fun (tok : Language.token) ->
    (tok.from, tok.to_)) |> List.of_seq in
  check "merged tokens preserve UTF-16 offsets and line gaps"
    [ (0, 3); (5, 6) ] coordinates;
  check "parse observes blank lines" (Ok (Some 1)) (Language.indent parsed 6);
  let no_merge = Language.define { parser with merge_tokens = false } in
  check "merge can be disabled" 4 (List.length (styles no_merge input));
  let long = Language.parse lang (doc (String.make 10_020 'x')) |> Result.get_ok in
  check "overlong line preserves upstream cutoff" [10_002]
    (Language.tokens long |> Seq.map (fun (tok : Language.token) -> tok.to_) |> List.of_seq);
  let tries = ref 0 in
  let stalled = Language.define { parser with token = (fun _ _ -> incr tries; None) } in
  check "nonadvancing tokenizer errors at the absolute position"
    (Error (Language.Failed_to_advance { position = 1 })) (Language.parse stalled (doc "\nx"));
  check "nonadvancing tokenizer gets ten attempts" 10 !tries

let regexp_suffix () =
  let re = Mode.regexp "^([a-z])(?:(b)|(z))?" in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (text "💡ab cz") in
  Stream.set_pos stream 2;
  let capture index matches = Option.map State.Utf16.to_utf8 matches.(index) in
  let first = Mode.match_regexp re stream |> Option.get in
  check "suffix anchors and captures"
    [Some "ab"; Some "a"; Some "b"; None] (List.init 4 (fun i -> capture i first));
  check "suffix matcher advances in UTF-16" 4 (Stream.pos stream);
  Stream.set_pos stream 5;
  let second = Mode.match_regexp ~consume:false re stream |> Option.get in
  check "same input uses a fresh suffix" (Some "z") (capture 3 second);
  check "lookahead keeps its position" 5 (Stream.pos stream);
  Stream.set_string stream (text "00000y");
  let replaced = Mode.match_regexp re stream |> Option.get in
  check "changing the line invalidates the regex cache" (Some "y") (capture 0 replaced)

let () =
  parse_content ();
  state_reuse ();
  find_indent_state ();
  viewport_parsing ();
  supports_gaps ();
  indent_facets ();
  metadata_and_tab_width ();
  utf16_progress_and_blank_lines ();
  regexp_suffix ();
  print_endline "Stream language passed 8 upstream behavior projections and 3 integration groups"
