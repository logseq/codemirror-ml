(* Direct RegExpCursor fixtures from test/test-cursor.ts at
   d1153bef3f36e9576108f928f0bc3251ff7ba4c9.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license. *)

open Codemirror_ml_search
open Search_text
open Codemirror_ml_state

let ascii text = of_utf16 (Utf16.of_utf8 text)
let span from to_ = { from; to_ }

let regexp_cursor ?from ?to_ doc query =
  match Search_state.get_document_cursor ?from ?to_ doc query with
  | Ok next ->
    fun () -> (
      match next () with
      | Some (Search_state.Regexp matched) -> Some matched
      | Some (Search_state.String _) -> failwith "expected regexp result"
      | None -> None)
  | Error _ -> failwith "unexpected regexp syntax error"

let cursor ?(from = 0) ?to_ ?(ignore_case = false) lines pattern =
  let doc = Text.of_lines (List.map Utf16.of_utf8 lines) in
  let query = Search_state.query ~regexp:true ~case_sensitive:(not ignore_case) (Utf16.of_utf8 pattern) in
  regexp_cursor ~from ?to_ doc query

let expect name expected next =
  let actual =
    Seq.unfold (fun () -> Option.map (fun (m : Search_regexp.t) -> (m.span.from, m.span.to_), ()) (next ())) ()
    |> List.of_seq
  in
  if expected <> actual then failwith name

let expect_query name query fixture =
  let doc = Buffer.create (String.length fixture) in
  let start = ref 0 and matches = ref [] in
  String.iter
    (function
      | '[' -> start := Buffer.length doc
      | ']' -> matches := (!start, Buffer.length doc) :: !matches
      | c -> Buffer.add_char doc c)
    fixture;
  let doc = Text.of_string (Utf16.of_utf8 (Buffer.contents doc)) in
  expect name (List.rev !matches) (regexp_cursor doc query)

let upstream_query_cases () =
  let query ?case_sensitive ?whole_word ?test pattern =
    Search_state.query ~regexp:true ?case_sensitive ?whole_word ?test (Utf16.of_utf8 pattern)
  in
  expect_query "can match regular expressions" (query "a..b") "[appb] apb";
  expect_query "can match case-insensitive regular expressions"
    (query ~case_sensitive:false "a..b") "[Appb] Apb";
  expect_query "can match regular expressions by word"
    (query ~whole_word:true "a..") "[aap] baap aapje [a--]w";
  expect_query "can continue after whole-word regexp mismatches"
    (query ~whole_word:true "a\\sb") "xa b [a b]";
  let test matched state { from; to_ } =
    let original = Text.slice_string (Editor_state.doc state) ~from ~to_ () in
    if not (Utf16.equal (to_utf16 matched) original) then failwith "filter match text";
    not (equal matched (ascii "aa"))
  in
  expect_query "can filter regexp matches with a test function"
    (query ~test "a.") "[ab] aa [ac]"

let regexp_navigation () =
  let query = Search_state.query ~regexp:true (Utf16.of_utf8 "a.") in
  let find command from to_ =
    let state =
      Editor_state.create ~doc:(Change.Set.String (Utf16.of_utf8 "ax ay"))
        ~selection:(Editor_selection.single from ~head:to_)
        ~extensions:(Search_state.search ()) ()
    in
    let state =
      Transaction.state (Editor_state.update state
        [ Transaction.spec ~effects:[ State_effect.of_ Search_state.set_search_query query ] () ])
    in
    let result = ref None in
    if not (command ~state ~dispatch:(fun transaction -> result := Some transaction)) then
      failwith "expected regexp navigation match";
    let range = Editor_selection.main (Transaction.new_selection (Option.get !result)) in
    span (Selection_range.from range) (Selection_range.to_ range)
  in
  if find Search_state.find_next 3 5 <> span 0 2 ||
     find Search_state.find_previous 0 2 <> span 3 5 then
    failwith "regexp navigation wraps at both ends"

let () =
  expect "finds all matches in a simple string" [ 0, 3; 8, 11; 16, 19 ]
    (cursor [ "one two one two one" ] "one");
  expect "matches by-line" [ 0, 3; 4, 7; 8, 13; 19, 23; 24, 27 ]
    (cursor [ "one two"; "three four five"; "six" ] "^\\w+|\\w+$");
  expect "handles empty lines" [ 0, 3; 4, 4; 5, 8 ]
    (cursor [ "one"; ""; "two" ] ".*");
  expect "handles empty documents" [ 0, 0 ] (cursor [ "" ] ".*");
  expect "handles empty documents (no match)" [] (cursor [ "" ] "okay");
  expect "properly cuts off long matches" [ 3, 6 ]
    (cursor ~from:3 ~to_:6 [ "abcdefghi" ] ".*");
  expect "can match case-insensitively" [ 3, 6 ]
    (cursor ~ignore_case:true [ "abcdefghi" ] "DEF");
  expect "matches across lines" [ 2, 5 ] (cursor [ "abc"; "def" ] "c\nd");
  List.iter
    (fun pattern ->
      expect ("detects multi-line regexps " ^ pattern) [ 2, 5 ]
        (cursor [ "abc"; "def" ] pattern))
    [ "c\\sd"; "c\\Wd"; "c\\Dd"; "c[^x]d" ];
  let line = String.concat "" (List.init 10 (fun _ -> "1234567890")) in
  let doc = List.init 100 (fun _ -> line) in
  let doc_length = String.length (String.concat "\n" doc) in
  let found = Option.get (cursor doc "[^]*" ()) in
  if found.span <> span 0 doc_length || length found.matched <> doc_length then
    failwith "can match a large document";
  expect "will match line starts properly in multiline mode" [ 2, 11 ]
    (cursor [ "x"; "a1111"; "111a1111" ] "^a(1|\\s)*");
  expect "will match line ends properly in multiline mode" [ 6, 15 ]
    (cursor [ "x"; "111p111"; "1111p" ] "(1|\\s)*p$");
  upstream_query_cases ();
  regexp_navigation ();
  print_endline "Production State: 11 upstream RegExpCursor cases, 5 upstream regexp SearchQuery cases, and regexp navigation passed"
