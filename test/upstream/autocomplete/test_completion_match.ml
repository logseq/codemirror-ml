open Codemirror_ml_autocomplete.Filter

let ascii s = Array.init (String.length s) (fun i -> Char.code s.[i])
let append = Array.append
let upper_deseret = [| 0xd801; 0xdc00 |]
let lower_deseret = [| 0xd801; 0xdc28 |]
let lone_high = [| 0xd801 |]
let dotted_i = [| 0x130 |]
let acute_e = [| 0xe9 |]
let decomposed_e = [| 0x65; 0x301 |]
let equal_units left right =
  List.equal Int.equal (Array.to_list left) (Array.to_list right)

(* Casing vectors used by these fixtures, taken from JS string casing.
   The integration host supplies the full Unicode implementation. *)
let lowercase units =
  if equal_units units [| 0x39f; 0x3a3 |] then [| 0x3bf; 0x3c2 |]
  else if equal_units units dotted_i then [| 0x69; 0x307 |]
  else if equal_units units upper_deseret then lower_deseret
  else Array.map (fun c -> if c >= 65 && c <= 90 then c + 32 else c) units

let uppercase units =
  if equal_units units [| 0xdf |] then ascii "SS"
  else if equal_units units lower_deseret then upper_deseret
  else
    Array.map
      (fun c ->
        if c >= 97 && c <= 122 then c - 32
        else if c = 0xe9 then 0xc9
        else if c = 0xff then 0x178
        else c)
      units

let unicode = { lowercase; uppercase }
let f = fuzzy ~unicode
let s = strict ~unicode
let hit score spans = Some { score; spans }

let equal_span (a, b) (c, d) = Int.equal a c && Int.equal b d

let equal_match a b =
  Int.equal a.score b.score && List.equal equal_span a.spans b.spans

let show = function
  | None -> "no match"
  | Some { score; spans } ->
    let spans = List.map (fun (a, b) -> Printf.sprintf "%d-%d" a b) spans in
    Printf.sprintf "%d [%s]" score (String.concat "; " spans)

let check name matcher labels expected =
  let actual = List.map (run matcher) labels in
  List.iteri
    (fun i (got, want) ->
      if not (Option.equal equal_match got want) then
        failwith (Printf.sprintf "%s, candidate %d: expected %s, got %s"
                    name (i + 1) (show want) (show got)))
    (List.combine actual expected)

let strings name make pattern words expected =
  check name (make (ascii pattern)) (List.map ascii words) expected

(* Matcher-only projections of webtest-autocomplete.ts, in original option
   encounter order. The pinned filter.ts supplied the scores and spans. *)
let upstream () =
  let words = ["one"; "onetwothree"; "OneTwoThree"; "two"; "three"] in
  let ott_spans = [0, 1; 3, 4; 6, 7] in
  strings "prefers by-word matches" f "ott" words
    [None; hit (-1311) ott_spans; hit (-311) ott_spans; None; None];
  strings "only shows prefix matches for single-letter queries" f "t" words
    [None; None; None; hit (-100) [0, 1]; hit (-100) [0, 1]];
  strings "doesn't allow split matches for two-letter queries" f "wr" words
    [None; None; None; None; None];
  strings "prefers case-matched completions" f "eTw" words
    [None; hit (-911) [2, 5]; hit (-711) [2, 5]; None; None];
  strings "allows everything for empty patterns" f "" ["a"; "b"; "foo"]
    [hit (-100) []; hit (-100) []; hit (-100) []];
  strings "handles all-uppercase words" f "sel" ["SCOPE_CATALOG"; "SELECT"; "SELECTIVE"]
    [hit (-1313) [0, 1; 4, 5; 10, 11]; hit (-306) [0, 3]; hit (-309) [0, 3]];
  strings "penalizes by-word matches with gaps" f "abc" ["xabc"; "aVeryBigCar"]
    [hit (-704) [1, 4]; hit (-2111) [0, 1; 5, 6; 8, 9]];
  strings "prefers shorter options" f "hair" ["aVerySmallChair"; "Hairstyle"; "chair"; "BigChair"]
    [hit (-715) [11, 15]; hit (-309) [0, 4]; hit (-705) [1, 5]; hit (-708) [4, 8]]

let strict_oracle () =
  strings "strict empty pattern" s "" [""; "a"] [hit 0 [0, 0]; hit (-100) [0, 0]];
  strings "strict literal and folded prefixes" s "Ab" ["Ab"; "Abc"; "ab"; "aBc"; "a"; "a_b"; "xAb"]
    [hit 0 [0, 2]; hit (-100) [0, 2]; hit (-200) [0, 2]; hit (-300) [0, 2];
     None; None; None];
  check "strict lowercases the complete sliced prefix" (s [| 0x3bf; 0x3c2 |])
    [[| 0x39f; 0x3a3; 0x78 |]] [hit (-300) [0, 2]];
  check "strict compares the full lowercase expansion" (s (ascii "i"))
    [dotted_i; ascii "I"] [None; hit (-200) [0, 1]];
  check "strict does not normalize" (s acute_e) [decomposed_e] [None];
  check "strict prefix can bisect a pair" (s lone_high) [upper_deseret] [hit (-100) [0, 1]]

let fuzzy_oracle () =
  strings "fuzzy empty pattern and label" f "" [""] [hit (-100) []];
  strings "short, literal, adjacent, overlapping and word-start matches" f "ab"
    [""; "ab"; "abc"; "AB"; "AAB"; "__AB"; "a_b"; "aXb"]
    [None; hit 0 [0, 2]; hit (-100) [0, 2]; hit (-202) [0, 2]; None;
     hit (-904) [2, 4]; hit (-103) [0, 1; 2, 3]; None];
  strings "subsequence fallback and merged highlights" f "abc" ["axbc"; "xaxbxc"]
    [hit (-1304) [0, 1; 2, 4]; hit (-2006) [1, 2; 3, 4; 5, 6]];
  let clean = hit (-1005) [2, 3; 4, 5] and used = hit (-2105) [2, 3; 4, 5] in
  strings "reused word-start buffer" f "ab" ["x.A_B"; "x.A_B"] [clean; used];
  strings "early rejection leaves the buffer empty" f "ab" ["axxx"; "x.A_B"] [None; clean];
  strings "literal prefix leaves the buffer empty" f "ab" ["ab"; "x.A_B"] [hit 0 [0, 2]; clean];
  strings "late rejection can populate the buffer" f "ab" ["aaxb"; "x.A_B"] [None; used];
  let dots n = String.make n '.' in
  strings "fuzzy cutoff and unbounded literal search" f "ab"
    ["a" ^ dots 198 ^ "B"; "a" ^ dots 199 ^ "B"; dots 201 ^ "ab"]
    [hit (-500) [0, 1; 199, 200]; None; hit (-903) [201, 203]];
  strings "literal search handles overlapping prefixes" f "aaab" ["xaaaaab"]
    [hit (-707) [3, 7]];
  check "fuzzy uses the first code point of an uppercase expansion" (f [| 0xdf |])
    [ascii "S"; [| 0xdf |]; ascii "SS"; [| 0x78; 0xdf |]]
    [hit (-200) [0, 1]; hit 0 [0, 1]; hit (-300) [0, 1]; None];
  check "fuzzy does not normalize" (f acute_e) [decomposed_e] [None];
  let boundary c = [| 0x61; 0x5f; c; 0x2e; 0x62 |] in
  check "non-ASCII word classification starts at 0xff" (f (ascii "ab"))
    [boundary 0xe9; boundary 0xff] [hit (-105) [0, 1; 4, 5]; hit (-1905) [0, 1; 4, 5]];
  check "single astral code point matches only the start" (f upper_deseret)
    [lower_deseret; append upper_deseret (ascii "x"); lone_high]
    [hit (-200) [0, 2]; hit (-100) [0, 2]; None];
  check "folded adjacent end uses the last start plus one" (f (append (ascii "a") upper_deseret))
    [append (ascii "A") lower_deseret; append (ascii "__A") lower_deseret]
    [hit (-303) [0, 2]; hit (-905) [2, 4]];
  check "scan can finish a pair crossing its cutoff" (f (append (ascii "a") upper_deseret))
    [append (ascii ("a" ^ dots 198)) lower_deseret; append (ascii ("a" ^ dots 199)) lower_deseret]
    [hit (-501) [0, 1; 199, 201]; None];
  check "word-start highlights merge complete adjacent code points"
    (f (append (ascii "a") lower_deseret)) [append (ascii "a") upper_deseret] [hit (-303) [0, 3]];
  check "fuzzy traversal preserves lone high surrogates" (f lone_high)
    [upper_deseret; append lone_high upper_deseret; append lone_high (ascii "a")]
    [None; hit (-100) [0, 1]; hit (-100) [0, 1]];
  check "literal search may begin on a low surrogate" (f [| 0xdc00; 0x62 |])
    [append upper_deseret (ascii "b")] [hit (-703) [1, 3]]

let run_tests () =
  upstream ();
  strict_oracle ();
  fuzzy_oracle ();
  print_endline "Filter: all upstream projections and oracle fixtures passed"
