(* Adapted from @codemirror/language test/test-stream-parser.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module S = Codemirror_ml_state
module State = S.Editor_state
module Stream = Stream_parser.String_stream
module Tokenizer = Codemirror_ml_streamparser.Stream_parser
module Tag = Codemirror_ml_lezer_highlight.Highlight.Tag

let text = S.Utf16.of_utf8
let range from to_ = Range.make ~from ~to_
let check label value = if not value then failwith label
let start_states = ref 0
let keywords = List.map text [ "if"; "else"; "return" ]
let line_comment = text "//"
let digit unit = 0x30 <= unit && unit <= 0x39

let word unit =
  digit unit
  || (0x41 <= unit && unit <= 0x5a)
  || unit = 0x5f
  || (0x61 <= unit && unit <= 0x7a)

let eat_while stream accept =
  let source = Stream.string stream in
  let start = Stream.pos stream and length = S.Utf16.length source in
  let rec scan i =
    if i < length && accept (S.Utf16.get source i) then scan (i + 1) else i
  in
  let end_pos = scan start in
  Stream.set_pos stream end_pos;
  end_pos > start

let eat_string stream =
  let source = Stream.string stream in
  let pos = Stream.pos stream and length = S.Utf16.length source in
  if S.Utf16.get source pos <> 0x22 then false
  else
    let rec close i =
      if i = length then false
      else if S.Utf16.get source i = 0x22 then (
        Stream.set_pos stream (i + 1);
        true)
      else close (i + 1)
    in
    close (pos + 1)

let eat_punctuation stream =
  let pos = Stream.pos stream in
  match S.Utf16.get (Stream.string stream) pos with
  | 0x28 | 0x29 | 0x3b | 0x7b | 0x7d ->
      Stream.set_pos stream (pos + 1);
      true
  | _ -> false

let language =
  Tokenizer.create
    ~start_state:(fun _ ->
      incr start_states;
      ref 0)
    ~copy_state:(fun state -> ref !state)
    ~indent:(fun state _ ~unit_width:_ -> Some !state)
    (fun stream state ->
      if Stream.eat_space stream then None
      else (
        incr state;
        if Stream.match_string stream line_comment then (
          Stream.skip_to_end stream;
          Some "lineComment")
        else if eat_string stream then Some "string"
        else if eat_while stream digit then Some "number"
        else if eat_while stream word then
          Some
            (if List.exists (S.Utf16.equal (Stream.current stream)) keywords
             then "keyword"
             else "variableName")
        else if eat_punctuation stream then Some "punctuation"
        else (
          ignore (Stream.next stream);
          Some "invalid")))
  |> Stream_parser.define

let parse ?ranges language source =
  Parser.parse ?ranges (Language.parser language) (Input.of_text (text source))

let state source =
  State.create
    ~extensions:
      (S.Extension.group
         [
           Language.extension language;
           S.Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    ~doc:(S.Change_set.String (text source))
    ()

let edit state from to_ insert =
  let changes =
    S.Change_set.Edit
      {
        from;
        to_ = Some to_;
        insert = Some (S.Change_set.String (text insert));
      }
  in
  S.Transaction.state (State.update state [ S.Transaction.spec ~changes () ])

let set_viewport state from to_ =
  let context = Option.get (Language.parse_context state) in
  ignore (Parse_context.update_viewport context (range from to_))

let resolve tree pos = Tree.resolve ~side:Tree.Right tree pos
let name tree pos = Tree.Syntax_node.name (resolve tree pos)

let test_can_parse_content () =
  check "can parse content"
    (Tree.to_string (parse language "if (x) return 500")
    = "Document(keyword,punctuation,variableName,punctuation,keyword,number)")

let test_can_reuse_state_on_updates () =
  let initial =
    state
      (String.concat ""
         (List.init 100 (fun _ ->
              "// filler content\n\
               if (a) foo()\n\
               else if (b) bar()\n\
               else quux()\n\n")))
  in
  start_states := 0;
  ignore (edit initial 5000 5001 "");
  check "can reuse state on updates" (!start_states = 0)

let test_can_find_the_correct_parse_state_for_indentation () =
  let editor =
    state (String.concat "" (List.init 200 (fun _ -> "\"abcdefg\"\n")))
  in
  List.iter
    (fun (pos, expected) ->
      check
        ("indentation at " ^ string_of_int pos)
        (Indent.get_indentation_at editor pos = Some expected))
    [ (0, 0); (10, 1); (100, 10); (1000, 100) ]

let number_lines n =
  let line =
    "1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 \
     8 9 0\n"
  in
  String.concat "" (List.init n (fun _ -> line))

let test_will_make_up_a_state_when_the_viewport_is_far_away () =
  let initial = state (number_lines 100) in
  set_viewport initial 4000 8000;
  let editor = edit initial 3000 3000 (number_lines 10_000) in
  let tree = Language.syntax_tree editor in
  check "skipped range has no tokens" (name tree 10_000 = "Document");
  check "far viewport has tokens" (name tree 805_000 = "number");
  let size = ref 0 in
  Tree.iterate tree ~enter:(fun _ ->
      incr size;
      true);
  check "far viewport tree size" (2000 < !size && !size < 4000);
  set_viewport editor 4000 8000;
  let updated = Language.syntax_tree (edit editor 100_000 100_000 "?") in
  check "new viewport fills skipped tokens" (name updated 5000 = "number");
  check "newly offscreen tokens stay skipped" (name updated 50_000 = "Document")

let test_does_not_parse_beyond_the_viewport () =
  let initial = state (number_lines 100) in
  set_viewport initial 0 4000;
  let tree = Language.syntax_tree (edit initial 5000 5000 (number_lines 100)) in
  check "visible tokens" (name tree 2000 = "number");
  check "offscreen tokens" (name tree 6000 = "Document")

let test_supports_gaps () =
  let tree =
    parse language "1 50 xxx\nxxx\nxxx 60\n70 xxx80xxx 9xxx0"
      ~ranges:[ range 0 5; range 16 23; range 26 28; range 31 33; range 36 37 ]
  in
  check "tokens across gaps"
    (Tree.to_string tree = "Document(number,number,number,number,number,number)");
  List.iter
    (fun (pos, from, to_) ->
      let node = resolve tree pos in
      check
        ("number across gaps at " ^ string_of_int pos)
        (Tree.Syntax_node.name node = "number"
        && Tree.Syntax_node.from node = from
        && Tree.Syntax_node.to_ node = to_))
    [ (17, 17, 19); (20, 20, 22); (26, 26, 28); (32, 32, 37) ]

let test_accepts_custom_token_types () =
  let tag = Result.get_ok (Tag.define ()) in
  let language =
    Tokenizer.create
      ~start_state:(fun _ -> ())
      ~copy_state:Fun.id
      (fun stream () ->
        if eat_while stream word then Some "foo"
        else (
          ignore (Stream.next stream);
          None))
    |> Stream_parser.define ~token_table:[ ("foo", [ tag ]) ]
  in
  check "accepts custom token types"
    (Tree.to_string (parse language "hello") = "Document(foo)")

let upstream_cases =
  [
    (33, test_can_parse_content);
    (38, test_can_reuse_state_on_updates);
    (49, test_can_find_the_correct_parse_state_for_indentation);
    (67, test_will_make_up_a_state_when_the_viewport_is_far_away);
    (88, test_does_not_parse_beyond_the_viewport);
    (104, test_supports_gaps);
    (115, test_accepts_custom_token_types);
  ]

let () =
  List.iter (fun (_, test) -> test ()) upstream_cases;
  Printf.printf "StreamLanguage upstream cases passed (%d)\n"
    (List.length upstream_cases)
