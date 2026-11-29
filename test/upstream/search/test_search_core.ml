(* Direct ports from CodeMirror search's test-cursor.ts and test-query.ts at
   d1153bef. Copyright (C) 2018-2022 by Marijn Haverbeke and others.
   MIT licensed. *)

open Codemirror_ml_search

module Text = Search_text
module State = Codemirror_ml_state
open Search_core

let units values = Text.of_code_units (Array.of_list values)

let ascii text =
  Text.of_code_units
    (Array.init (String.length text) (fun i -> Char.code text.[i]))

let join = Text.concat

let map_units transform text =
  let rec loop index parts =
    if index = Text.length text then join (List.rev parts)
    else loop (index + 1) (transform (Text.get text index) :: parts)
  in
  loop 0 []

let lower_ascii =
  map_units (function
    | code when code <= 255 ->
        units [ Char.code (Char.lowercase_ascii (Char.chr code)) ]
    | code -> units [ code ])

let upper_fixture =
  map_units (function
    | 0x00DF -> ascii "SS"
    | code when code <= 255 ->
        units [ Char.code (Char.uppercase_ascii (Char.chr code)) ]
    | code -> units [ code ])

let nfkd text =
  Text.to_utf16 text |> Codemirror_unicode.Normalize.nfkd |> Text.of_utf16

let document text =
  State.Text.of_string ~line_separator:(State.Utf16.of_utf8 "\n") (Text.to_utf16 text)

let cluster_break_ascii text position = function
  | Forward -> min (Text.length text) (position + 1)
  | Backward -> max 0 (position - 1)

let is_word_ascii cluster =
  Text.length cluster = 1
  &&
  match Text.get cluster 0 with
  | code when code >= 65 && code <= 90 -> true
  | code when code >= 97 && code <= 122 -> true
  | code when code >= 48 && code <= 57 -> true
  | 95 -> true
  | _ -> false

let unicode =
  {
    nfkd;
    lowercase = lower_ascii;
    cluster_break = cluster_break_ascii;
  }

let environment doc = { doc; context = doc; unicode; is_word = is_word_ascii }

let rec all advance cursor found =
  match advance cursor with
  | Some value -> all advance cursor (value :: found)
  | None -> List.rev found

let tuple { Search_cursor.span = { from; to_ }; precise } = (from, to_, precise)

let show matches =
  List.map
    (fun (from, to_, precise) -> Printf.sprintf "(%d,%d,%b)" from to_ precise)
    matches
  |> String.concat ", "

let expect_matches ?(overlap = false) cursor expected =
  let advance = if overlap then next_overlapping else next in
  let found = List.map tuple (all advance cursor []) in
  if found <> expected then
    failwith
      (Printf.sprintf "expected [%s], got [%s]" (show expected) (show found))

let precise ranges = List.map (fun (from, to_) -> (from, to_, true)) ranges
let cursor ?normalize ?test ?from ?to_ ~query text =
  string_cursor ~nfkd ?normalize ?test ?from ?to_ ~query (Text.of_document (document text))

let assert_text actual expected =
  if not (Text.equal actual expected) then failwith "different UTF-16 text"

let check condition description = if not condition then failwith description

let marked_doc marked =
  let content = Buffer.create (String.length marked) in
  let start = ref None in
  let spans = ref [] in
  String.iter
    (function
      | '[' -> start := Some (Buffer.length content)
      | ']' ->
          let from = Option.get !start in
          spans := (from, Buffer.length content) :: !spans;
          start := None
      | char -> Buffer.add_char content char)
    marked;
  (ascii (Buffer.contents content), List.rev !spans)

let state_cursor ?from ?to_ doc spec =
  match Search_state.get_document_cursor ?from ?to_ (document doc) spec with
  | Ok next ->
      fun () ->
        (match next () with
        | Some (Search_state.String matched) -> Some matched
        | Some (Search_state.Regexp _) -> failwith "expected string match"
        | None -> None)
  | Error _ -> failwith "could not open string cursor"

let check_query spec marked =
  let doc, spans = marked_doc marked in
  let found =
    all (fun next -> next ()) (state_cursor doc spec) []
    |> List.map (fun { Search_cursor.span = { from; to_ }; _ } -> (from, to_))
  in
  if found <> spans then
    failwith
      (Printf.sprintf "expected [%s], got [%s]"
         (show (precise spans))
         (show (precise found)))

let doc_one = ascii "one two one two one"
let part_one = ascii "one"
let e_acute = units [ 0x00E9 ]
let e_then_acute = units [ 0x0065; 0x0301 ]
let centi = units [ 0x3322 ]
let metre = units [ 0x334D ]
let height = join [ units [ 0x9AD8; 0x3055 ]; ascii "180" ]
let shelf = units [ 0x306E; 0x68DA ]
let height_centi = join [ height; centi; shelf ]
let match_compatibility doc pattern = cursor ~query:(units pattern) doc

let upstream_cursor =
  [
    (* test-cursor.ts:12 *)
    ( "finds all matches in a simple string",
      fun () ->
        expect_matches
          (cursor ~query:part_one doc_one)
          (precise [ (0, 3); (8, 11); (16, 19) ]) );
    (* test-cursor.ts:17 *)
    ( "finds only matches in the given region",
      fun () ->
        expect_matches
          (cursor ~from:2 ~to_:17 ~query:part_one doc_one)
          (precise [ (8, 11) ]) );
    (* test-cursor.ts:22 *)
    ( "can cross lines",
      fun () ->
        expect_matches
          (cursor ~query:part_one (ascii "one two\none two\none"))
          (precise [ (0, 3); (8, 11); (16, 19) ]) );
    (* test-cursor.ts:27 *)
    ( "can normalize case",
      fun () ->
        expect_matches
          (cursor ~from:0 ~to_:19 ~normalize:lower_ascii ~query:part_one
             (ascii "ONE two oNe two one"))
          (precise [ (0, 3); (8, 11); (16, 19) ]) );
    (* test-cursor.ts:32 *)
    ( "doesn't get confused by expanding transforms",
      fun () ->
        let street = join [ ascii "stra"; units [ 0x00DF ]; ascii "e" ] in
        expect_matches
          (cursor ~from:0 ~to_:14 ~normalize:upper_fixture ~query:street
             (join [ ascii "Auf die S"; Text.slice street ~from:1 ~to_:6 ]))
          (precise [ (8, 14) ]) );
    (* test-cursor.ts:37 *)
    ( "normalizes composed chars",
      fun () ->
        let composed = join [ ascii "h"; e_acute; e_acute ] in
        let decomposed = join [ ascii "h"; e_then_acute; e_then_acute ] in
        expect_matches (cursor ~query:decomposed composed) (precise [ (0, 3) ]);
        expect_matches (cursor ~query:composed decomposed) (precise [ (0, 5) ])
    );
    (* test-cursor.ts:44 *)
    ( "can match across lines",
      fun () ->
        expect_matches
          (cursor ~query:(ascii "two\nthree") (ascii "one two\nthree four"))
          (precise [ (4, 13) ]) );
    (* test-cursor.ts:49 *)
    ( "can search an empty document",
      fun () -> expect_matches (cursor ~query:(ascii "aaaa") Text.empty) [] );
    (* test-cursor.ts:53 *)
    ( "doesn't include overlapping results",
      fun () ->
        expect_matches
          (cursor ~query:(ascii "fofo") (ascii "fofofofo"))
          (precise [ (0, 4); (4, 8) ]) );
    (* test-cursor.ts:57 *)
    ( "includes overlapping results with nextOverlapping",
      fun () ->
        expect_matches ~overlap:true
          (cursor ~query:(ascii "fofo") (ascii "fofofofo"))
          (precise [ (0, 4); (2, 6); (4, 8) ]) );
    (* test-cursor.ts:64 *)
    ( "will mark matched partial normalized content as imprecise",
      fun () ->
        expect_matches
          (cursor ~query:(ascii " ") (units [ 0x00B4 ]))
          [ (0, 1, false) ] );
    (* test-cursor.ts:68 *)
    ( "produces the correct range for astral chars that get normalized to \
       non-astral",
      fun () ->
        let mathematical_sigma = units [ 0xD835; 0xDF0E ] in
        expect_matches
          (cursor ~query:mathematical_sigma mathematical_sigma)
          (precise [ (0, 2) ]) );
    (* test-cursor.ts:72 *)
    ( "can handle normalizers that remove text",
      fun () ->
        let remove_vowels =
          map_units (function
            | 0x61 | 0x65 | 0x75 | 0x6F | 0x69 -> Text.empty
            | value -> units [ value ])
        in
        expect_matches
          (cursor ~from:0 ~to_:5 ~normalize:remove_vowels ~query:(ascii "halal")
             (ascii "hello"))
          (precise [ (0, 4) ]) );
    (* test-cursor.ts:76 *)
    ( "matches full compatibility-character expansions",
      fun () ->
        expect_matches
          (match_compatibility height_centi [ 0x30BB; 0x30F3; 0x30C1 ])
          (precise [ (5, 6) ]) );
    (* test-cursor.ts:81 *)
    ( "matches prefixes inside compatibility-character expansions",
      fun () ->
        expect_matches
          (match_compatibility height_centi [ 0x30BB; 0x30F3 ])
          [ (5, 6, false) ] );
    (* test-cursor.ts:86 *)
    ( "matches suffixes inside compatibility-character expansions",
      fun () ->
        expect_matches
          (match_compatibility height_centi [ 0x30F3; 0x30C1 ])
          [ (5, 6, false) ] );
    (* test-cursor.ts:91 *)
    ( "matches characters completely inside compatibility-character expansions",
      fun () ->
        expect_matches
          (match_compatibility height_centi [ 0x30F3 ])
          [ (5, 6, false) ] );
    (* test-cursor.ts:95 *)
    ( "matches across compatibility-character expansion boundaries",
      fun () ->
        let doc = join [ height; centi; metre; shelf ] in
        expect_matches
          (match_compatibility doc [ 0x30C1; 0x30E1 ])
          [ (5, 7, false) ] );
  ]

let after_first_match matched doc ({ from; to_ } : span) =
  assert_text matched (Text.slice doc ~from ~to_);
  from > 0

let state_after_first_match matched state ({ from; to_ } : span) =
  let original = State.Editor_state.slice_doc state ~from ~to_ () |> Text.of_utf16 in
  assert_text matched original;
  from > 0

let upstream_query =
  [
    (* test-query.ts:18 *)
    ( "can match plain strings",
      fun () -> check_query (query (ascii "abc")) "[abc] flakdj a[abc] aabbcc"
    );
    (* test-query.ts:22 *)
    ( "skips overlapping matches",
      fun () -> check_query (query (ascii "aba")) "[aba]b[aba]." );
    (* test-query.ts:26 *)
    ( "can match case-insensitive strings",
      fun () ->
        check_query
          (query ~case_sensitive:false (ascii "abC"))
          "[aBc] flakdj a[ABC]" );
    (* test-query.ts:30 *)
    ( "can match across lines",
      fun () -> check_query (query (ascii "a\\nb")) "a [a\nb] b" );
    (* test-query.ts:34 *)
    ( "can match across multiple lines",
      fun () -> check_query (query (ascii "a\\nb\\nc\\nd")) "a [a\nb\nc\nd] e"
    );
    (* test-query.ts:38 *)
    ( "can match literally",
      fun () -> check_query (query ~literal:true (ascii "a\\nb")) "a\nb [a\\nb]"
    );
    (* test-query.ts:42 *)
    ( "can match by word",
      fun () ->
        check_query
          (query ~whole_word:true (ascii "hello"))
          "[hello] hellothere [hello]\nello ahello ohellop" );
    (* test-query.ts:46 *)
    ( "doesn't match non-words by word",
      fun () ->
        check_query (query ~whole_word:true (ascii "^_^")) "x[^_^]y [^_^]" );
    (* test-query.ts:50 *)
    ( "properly applies by-word rules at the end of the search range",
      fun () ->
        let next = state_cursor ~from:0 ~to_:3 (ascii "abcd")
            (query ~whole_word:true (ascii "abc")) in
        check (next () = None) "bounded search must use the outer word boundary" );
    (* test-query.ts:66 *)
    ( "can filter string matches with a test function",
      fun () ->
        check_query (query ~test:state_after_first_match (ascii "ab")) "ab a[ab] [ab]"
    );
    (* test-query.ts:76 *)
    ( "combines whole-word matches with a test function",
      fun () ->
        check_query
          (query ~whole_word:true ~test:state_after_first_match (ascii "ab"))
          "ab xab [ab]" );
  ]

let supplemental =
  [
    ( "preserves paired and isolated UTF-16 code units in either search boundary",
      fun () ->
        let original =
          [| 0xD83D; 0xDE00; 0xD800; 0x61; 0xDC00; 0xD83D; 0xDE00 |]
        in
        let doc = Text.of_code_units original in
        let view = Text.of_view ~length:(Text.length doc) ~get:(Text.get doc) in
        original.(2) <- 0;
        let extracted = Text.to_code_units view in
        extracted.(4) <- 0;
        expect_matches
          (cursor ~query:(units [ 0xD83D; 0xDE00 ]) view)
          (precise [ (0, 2); (5, 7) ]);
        expect_matches
          (cursor ~to_:1 ~query:(units [ 0xD83D ]) view)
          (precise [ (0, 1) ]);
        expect_matches
          (cursor ~from:1 ~query:(units [ 0xDE00 ]) view)
          (precise [ (1, 2); (6, 7) ]);
        expect_matches
          (cursor ~query:(units [ 0xD800; 0x61; 0xDC00 ]) view)
          (precise [ (2, 5) ]);
        expect_matches
          (cursor ~query:(units [ 0xD83D ]) view)
          [ (0, 2, false); (5, 7, false) ] );
    ( "filters a candidate without losing overlap state or losing later \
       normalized units",
      fun () ->
        let test { Search_cursor.span; _ } = span.from > 0 in
        expect_matches
          (cursor ~test ~query:(ascii "aba") (ascii "ababa"))
          (precise [ (2, 5) ]);
        let candidates = ref 0 in
        let accept_second _ =
          incr candidates;
          !candidates = 2
        in
        let extend text =
          if Text.equal text (ascii "x") then ascii "aaa" else text
        in
        expect_matches
          (cursor ~test:accept_second ~normalize:extend ~query:(ascii "a")
             (ascii "x"))
          [ (0, 1, false) ];
        check (!candidates = 2)
          "accepting a match should discard the remaining expansion" );
    ( "normalizes the query at once but normalizes individual source code points",
      fun () ->
        let transform text =
          if Text.equal text (ascii "ee") then ascii "e"
          else if Text.equal text (ascii "e") then ascii "oo"
          else if Text.equal text e_then_acute then
            join [ ascii "oo"; units [ 0x0301 ] ]
          else text
        in
        expect_matches
          (cursor ~normalize:transform ~query:(ascii "ee") (ascii "e"))
          [];
        expect_matches
          (cursor ~normalize:transform ~query:(ascii "oo") e_acute)
          [ (0, 1, false) ];
        expect_matches
          (cursor ~normalize:(fun _ -> Text.empty) ~query:(ascii "a") doc_one)
          [] );
    ( "uses the upstream query equality, validity and one-pass escape rules",
      fun () ->
        let raw =
          join [ ascii "\\n\\r\\t\\\\n\\q"; units [ 0xD800 ]; ascii "\\" ]
        in
        let decoded =
          join [ ascii "\n\r\t\\n\\q"; units [ 0xD800 ]; ascii "\\" ]
        in
        assert_text (unquote ~literal:false raw) decoded;
        assert_text (unquote ~literal:true raw) raw;
        let spec = query ~test:after_first_match raw in
        check
          (equal spec (query ~test:after_first_match ~literal:true raw))
          "literal should not affect equality";
        check
          (not (equal spec (query raw)))
          "distinct predicate identities should differ";
        check
          (not
             (equal spec
                (query ~test:after_first_match ~replace:(ascii "alt") raw)))
          "replacement should affect equality";
        check
          (valid ~valid_regexp:(fun _ -> false) spec)
          "string validity shouldn't depend on regexp validation";
        check
          (not (valid ~valid_regexp:(fun _ -> true) (query Text.empty)))
          "empty search is invalid";
        let regexp = query ~regexp:true raw in
        check
          (valid ~valid_regexp:(Text.equal raw) regexp)
          "regexp validation must use the raw pattern";
        check
          (not (valid ~valid_regexp:(fun _ -> false) regexp))
          "rejected regexp is invalid" );
    ( "uses host clusters to enforce word boundaries beyond the bounded range",
      fun () ->
        let doc =
          join [ ascii "xa"; units [ 0x0301 ]; ascii " a"; units [ 0x0301 ] ]
        in
        let accented_a = units [ 0x0061; 0x0301 ] in
        let is_word cluster =
          is_word_ascii cluster || Text.equal cluster accented_a
        in
        let cluster_break text pos = function
          | Forward
            when pos + 1 < Text.length text && Text.get text (pos + 1) = 0x0301
            ->
              pos + 2
          | Backward when pos >= 2 && Text.get text (pos - 1) = 0x0301 ->
              pos - 2
          | (Forward | Backward) as direction ->
              cluster_break_ascii text pos direction
        in
        let env =
          {
            doc;
            context = doc;
            unicode = { unicode with cluster_break };
            is_word;
          }
        in
        expect_matches
          (string_query_cursor ~from:1 env (query ~whole_word:true accented_a))
          (precise [ (4, 6) ]) );
    ( "navigates in both directions, wraps, skips the current span, and \
       crosses backward chunks",
      fun () ->
        let spec = query (ascii "aba") in
        let verify doc direction selection expected =
          let found =
            find_string (environment (ascii doc)) spec ~direction ~selection
          in
          check
            (Option.map tuple found = expected)
            "incorrect navigation result"
        in
        verify "ababa aba" Forward { from = 0; to_ = 3 } (Some (6, 9, true));
        verify "ababa aba" Forward { from = 6; to_ = 9 } (Some (0, 3, true));
        verify "ababa aba" Backward { from = 6; to_ = 9 } (Some (2, 5, true));
        verify "ababa aba" Backward { from = 0; to_ = 3 } (Some (6, 9, true));
        verify "aba" Forward { from = 0; to_ = 3 } None;
        verify "aba" Backward { from = 0; to_ = 3 } None;
        let doc = String.make 2 'x' ^ "aba" ^ String.make 10_001 'x' in
        let length = String.length doc in
        verify doc Backward { from = length; to_ = length } (Some (2, 5, true))
    );
  ]

let run_suite name cases =
  List.iter
    (fun (description, run) ->
      try run ()
      with exn ->
        failwith (name ^ " / " ^ description ^ ": " ^ Printexc.to_string exn))
    cases;
  Printf.printf "%s: %d passed\n%!" name (List.length cases)

let run () =
  run_suite "Upstream SearchCursor" upstream_cursor;
  run_suite "Upstream string SearchQuery" upstream_query;
  run_suite "Supplemental search core" supplemental

let () = run ()
