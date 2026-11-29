(* Direct RegExpCursor fixtures from test/test-cursor.ts at
   d1153bef3f36e9576108f928f0bc3251ff7ba4c9.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license. *)

open Codemirror_ml_search
open Search_text

let ascii text = of_code_units (Array.init (String.length text) (fun i -> Char.code text.[i]))
let span from to_ = { from; to_ }

(* Use the runtime's ECMAScript engine directly for the upstream cursor
   fixtures. Capture remapping is tested by the portable cursor suite. *)
module Cursor = Regexp_cursor.Make (struct
  type compiled = Js.Re.t
  type subject = Js.String.t
  type error = string

  let prepare text =
    let chunk_size = 4096 in
    Array.init ((length text + chunk_size - 1) / chunk_size) (fun i ->
        let start = i * chunk_size in
        Array.init (min chunk_size (length text - start)) (fun offset -> get text (start + offset))
        |> Js.String.fromCharCodeMany)
    |> Js.Array.join ~sep:""

  let compile ~pattern ~ignore_case =
    let flags = if ignore_case then "gmui" else "gmu" in
    try Ok (Js.Re.fromStringWithFlags (prepare pattern) ~flags)
    with Js.Exn.Error error ->
      Error (Option.value (Js.Exn.message error) ~default:"Invalid regular expression")

  let exec regexp subject ~from =
    Js.Re.setLastIndex regexp from;
    Option.map
      (fun found ->
        let matched = Js.Re.captures found |> fun groups -> Js.Nullable.toOption groups.(0) |> Option.get in
        let start = Js.Re.index found in
        { Regexp_cursor.full_match = span start (start + Js.String.length matched);
          captures = [||];
          named_groups = [] })
      (Js.Re.exec ~str:subject regexp)
end)

let backend = Cursor.backend ()

let cursor ?(from = 0) ?to_ ?(ignore_case = false) lines pattern =
  let doc = ascii (String.concat "\n" lines) in
  let to_ = Option.value to_ ~default:(length doc) in
  match backend.open_cursor ~pattern:(ascii pattern) ~ignore_case ~test:(fun _ -> true) ~from ~to_ doc with
  | Ok next -> next
  | Error error -> failwith error

let expect name expected next =
  let actual =
    Seq.unfold (fun () -> Option.map (fun (m : Search_regexp.t) -> (m.span.from, m.span.to_), ()) (next ())) ()
    |> List.of_seq
  in
  if expected <> actual then failwith name

let environment doc =
  let cluster_break text position = function
    | Search_core.Forward -> min (length text) (position + 1)
    | Backward -> max 0 (position - 1)
  in
  let is_word cluster =
    length cluster = 1 &&
    let unit = get cluster 0 in
    (48 <= unit && unit <= 57) || (65 <= unit && unit <= 90) ||
    (97 <= unit && unit <= 122) || unit = 95
  in
  { Search_core.doc;
    context = doc;
    unicode = { nfkd = Fun.id; lowercase = Fun.id; cluster_break };
    is_word }

let expect_query name query fixture =
  let doc = Buffer.create (String.length fixture) in
  let start = ref 0 and matches = ref [] in
  String.iter
    (function
      | '[' -> start := Buffer.length doc
      | ']' -> matches := (!start, Buffer.length doc) :: !matches
      | c -> Buffer.add_char doc c)
    fixture;
  let env = environment (ascii (Buffer.contents doc)) in
  match Search_core.regexp_query_cursor backend env query with
  | Ok next -> expect name (List.rev !matches) next
  | Error error -> failwith error

let upstream_query_cases () =
  let query ?case_sensitive ?whole_word ?test pattern =
    Search_core.query ~regexp:true ?case_sensitive ?whole_word ?test (ascii pattern)
  in
  expect_query "can match regular expressions" (query "a..b") "[appb] apb";
  expect_query "can match case-insensitive regular expressions"
    (query ~case_sensitive:false "a..b") "[Appb] Apb";
  expect_query "can match regular expressions by word"
    (query ~whole_word:true "a..") "[aap] baap aapje [a--]w";
  expect_query "can continue after whole-word regexp mismatches"
    (query ~whole_word:true "a\\sb") "xa b [a b]";
  let test matched doc { from; to_ } =
    if not (equal matched (slice doc ~from ~to_)) then failwith "filter match text";
    not (equal matched (ascii "aa"))
  in
  expect_query "can filter regexp matches with a test function"
    (query ~test "a.") "[ab] aa [ac]"

let regexp_navigation () =
  let env = environment (ascii "ax ay") in
  let query = Search_core.query ~regexp:true (ascii "a.") in
  let find direction selection =
    match Search_core.find_regexp backend env query ~direction ~selection with
    | Ok (Some found) -> found.span
    | Ok None -> failwith "expected regexp navigation match"
    | Error error -> failwith error
  in
  if find Search_core.Forward (span 3 5) <> span 0 2 ||
     find Search_core.Backward (span 0 2) <> span 3 5 then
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
  print_endline "11 upstream RegExpCursor cases, 5 upstream regexp SearchQuery cases, and navigation passed with Node's ECMAScript engine"
