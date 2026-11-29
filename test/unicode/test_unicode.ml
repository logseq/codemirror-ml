open Codemirror_unicode

let ok = function Ok value -> value | Error _ -> failwith "unexpected error"
let units input = ok (Utf16.of_code_units (Array.of_list input))
let utf8 input = ok (Utf16.of_utf8 input)
let check label expected actual = if expected <> actual then failwith label

let run name test =
  match test () with
  | () -> Printf.printf "PASS %s\n" name
  | exception exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let expect_invalid label f =
  match f () with exception Invalid_argument _ -> () | _ -> failwith label

let packed_sequence () =
  let source = Array.init 65536 Fun.id in
  let sequence = ok (Utf16.of_code_units source) in
  let length = Utf16.length sequence in
  let extracted = Utf16.to_code_units sequence in
  check "all 65536 units round-trip" source extracted;
  source.(0) <- 42;
  extracted.(0xffff) <- 0;
  check "input array is copied" 0 (Utf16.get sequence 0);
  check "output array is fresh" 0xffff (Utf16.get sequence 0xffff);
  let left = Utf16.sub sequence 0 0xdc00 in
  let right = Utf16.sub sequence 0xdc00 (length - 0xdc00) in
  check "length is in code units" 65536 length;
  check "equal concatenated views" true
    (Utf16.equal sequence (Utf16.concat [ left; Utf16.empty; right ]));
  check "equal nested views" true
    (Utf16.equal (Utf16.sub right 1 1) (units [ 0xdc01 ]));
  check "compact preserves even an isolated surrogate" [| 0xdc01 |]
    (Utf16.to_code_units (Utf16.compact (Utf16.sub right 1 1)));
  check "unequal views" false
    (Utf16.equal (Utf16.sub right 1 1) (Utf16.sub right 2 1));
  check "empty view at end" true
    (Utf16.equal Utf16.empty (Utf16.sub sequence length 0));
  expect_invalid "get at end" (fun () -> Utf16.get sequence length);
  expect_invalid "negative start" (fun () -> Utf16.sub sequence (-1) 1);
  expect_invalid "negative length" (fun () -> Utf16.sub sequence 0 (-1));
  expect_invalid "out-of-bounds range" (fun () -> Utf16.sub sequence 1 max_int);
  List.iter
    (fun value ->
      check "reject invalid units"
        (Error (Utf16.Invalid_code_unit { index = 1; value }))
        (Utf16.of_code_units [| 0; value; 0 |]))
    [ -1; 0x10000 ]

let utf8_round_trip () =
  let valid =
    [
      ("", [||]);
      ("\x00\x7f\xc2\x80\xdf\xbf\xe0\xa0\x80", [| 0; 0x7f; 0x80; 0x7ff; 0x800 |]);
      ("\xed\x9f\xbf\xee\x80\x80\xef\xbf\xbf", [| 0xd7ff; 0xe000; 0xffff |]);
      ("\xf0\x90\x80\x80\xf4\x8f\xbf\xbf", [| 0xd800; 0xdc00; 0xdbff; 0xdfff |]);
      ("\xef\xbb\xbf😎", [| 0xfeff; 0xd83d; 0xde0e |]);
    ]
  in
  List.iter
    (fun (bytes, expected) ->
      let sequence = utf8 bytes in
      check "decode UTF-8 boundaries" expected (Utf16.to_code_units sequence);
      check "encode UTF-8 boundaries" (Ok bytes) (Utf16.to_utf8 sequence))
    valid;
  let long = String.concat "" (List.init 32768 (fun _ -> "A😎é")) in
  let sequence = utf8 long in
  check "large UTF-8 input length" (32768 * 4) (Utf16.length sequence);
  check "large UTF-8 round-trip" (Ok long) (Utf16.to_utf8 sequence)

let rejects_invalid_utf8 () =
  List.iter
    (fun (input, byte_offset) ->
      check "first malformed subsequence"
        (Error (Utf16.Malformed_utf8 { byte_offset }))
        (Utf16.of_utf8 input))
    [
      ("\x80", 0);
      ("\xc0\x80", 0);
      ("A\xc2Z", 1);
      ("é\xe0\x9f\x80", 2);
      ("x\xf0\x90\x80", 1);
      ("a\xed\xa0\x80", 1);
      ("\xed\xbf\xbf", 0);
      ("\xf4\x90\x80\x80", 0);
      ("\xf5\x80\x80\x80", 0);
    ]

let surrogate_slices () =
  let pair = utf8 "😎" in
  let high = Utf16.sub pair 0 1 in
  let low = Utf16.sub pair 1 1 in
  check "high half is retained" [| 0xd83d |] (Utf16.to_code_units high);
  check "low half is retained" [| 0xde0e |] (Utf16.to_code_units low);
  check "high slice cannot see an out-of-view low" (Some 0xd83d)
    (Utf16.code_point_at high 0);
  check "high half cannot encode"
    (Error (Utf16.Unpaired_surrogate { index = 0; code_unit = 0xd83d }))
    (Utf16.to_utf8 high);
  check "low half cannot encode"
    (Error (Utf16.Unpaired_surrogate { index = 0; code_unit = 0xde0e }))
    (Utf16.to_utf8 low);
  check "rejoined halves encode" (Ok "😎")
    (Utf16.to_utf8 (Utf16.append high low));
  check "first error after a pair"
    (Error (Utf16.Unpaired_surrogate { index = 2; code_unit = 0xd83d }))
    (Utf16.to_utf8 (Utf16.concat [ pair; high; pair; low ]))

let code_points () =
  let text = units [ 0xd83d; 0xde0e; 0xd800; 0x61; 0xdc00 ] in
  check "CodeMirror code-point indexing"
    [
      None; Some 0x1f60e; Some 0xde0e; Some 0xd800; Some 0x61; Some 0xdc00; None;
    ]
    (List.init 7 (fun i -> Utf16.code_point_at text (i - 1)));
  List.iter
    (fun (code, size, expected) ->
      check "numeric code-point size" size (Utf16.code_point_size code);
      check "CodeMirror code-point packing" expected
        (Utf16.to_code_units (Utf16.from_code_point code)))
    [
      (-1, 1, [| 0xffff |]);
      (0xffff, 1, [| 0xffff |]);
      (0xd900, 1, [| 0xd900 |]);
      (0x10000, 2, [| 0xd800; 0xdc00 |]);
      (0x10ffff, 2, [| 0xdbff; 0xdfff |]);
      (0x110000, 2, [| 0xdc00; 0xdc00 |]);
      (0x7fffffff, 2, [| 0xd7bf; 0xdfff |]);
    ]

(* All five fixtures from @marijn/find-cluster-break 1.0.4,
   test/test-cluster.js. See src/unicode/LICENSE.upstream. *)
let upstream_cluster spec =
  let chunks = List.map utf8 (String.split_on_char '|' spec) in
  let text = Utf16.concat chunks in
  let length = Utf16.length text in
  let rec stops offset = function
    | [] -> check "end of final cluster" length offset
    | chunk :: rest ->
        let next = Grapheme.find_cluster_break text offset in
        check "UTF-16 break marker" (offset + Utf16.length chunk) next;
        stops next rest
  in
  stops 0 chunks

let cluster_conformance () =
  List.iter
    (fun (text, forward, backward, forward_bare, backward_bare) ->
      let trace forward include_extending =
        List.init
          (Utf16.length text + 1)
          (Grapheme.find_cluster_break ~forward ~include_extending text)
      in
      check "forward from every in-string offset" forward (trace true true);
      check "backward from every in-string offset" backward (trace false true);
      check "forward excluding extenders" forward_bare (trace true false);
      check "backward excluding extenders" backward_bare (trace false false))
    [
      (Utf16.empty, [ 0 ], [ 0 ], [ 0 ], [ 0 ]);
      ( utf8 "😀́a",
        [ 3; 3; 3; 4; 4 ],
        [ 0; 0; 0; 0; 3 ],
        [ 2; 2; 3; 4; 4 ],
        [ 0; 0; 0; 2; 3 ] );
      ( units [ 0xd83d; 0x41; 0xdc00 ],
        [ 1; 2; 3; 3 ],
        [ 0; 0; 1; 2 ],
        [ 1; 2; 3; 3 ],
        [ 0; 0; 1; 2 ] );
      ( utf8 "A‍B́",
        [ 4; 4; 4; 4; 4 ],
        [ 0; 0; 0; 0; 0 ],
        [ 3; 3; 3; 4; 4 ],
        [ 0; 0; 0; 0; 3 ] );
      ( utf8 "🇦🇧🇨🇩🇪",
        [ 4; 4; 4; 4; 8; 8; 8; 8; 10; 10; 10 ],
        [ 0; 0; 0; 0; 0; 4; 4; 4; 4; 8; 8 ],
        [ 4; 4; 4; 4; 8; 8; 8; 8; 10; 10; 10 ],
        [ 0; 0; 0; 0; 0; 4; 4; 4; 4; 8; 8 ] );
      ( utf8 "\r\n각",
        [ 1; 2; 3; 4; 5; 5 ],
        [ 0; 0; 1; 2; 3; 4 ],
        [ 1; 2; 3; 4; 5; 5 ],
        [ 0; 0; 1; 2; 3; 4 ] );
    ];
  check "forward from before start" 1
    (Grapheme.find_cluster_break (utf8 "́x") (-2));
  check "forward from beyond end" 4 (Grapheme.find_cluster_break Utf16.empty 2);
  check "backward from far beyond end" 1
    (Grapheme.find_cluster_break ~forward:false (utf8 "x") max_int);
  expect_invalid "out-of-bounds forward would overflow" (fun () ->
      Grapheme.find_cluster_break Utf16.empty max_int)

let extender_table () =
  List.iter
    (fun (code, expected) ->
      check "extender membership" expected (Grapheme.is_extending_char code))
    [
      (0x02ff, false);
      (0x0300, true);
      (0x036f, true);
      (0x0370, false);
      (0x0903, true);
      (0x0bc7, true);
      (0x102b, false);
      (0x1612a, true);
      (0x1f3fd, true);
      (0xe0020, false);
      (0x10ffff, false);
    ]

let columns () =
  let tab_size = 4 in
  let count text to_ = Column.count_column ~to_ ~tab_size text in
  let find text column =
    Column.find_column ~strict:true ~tab_size ~column text
  in
  List.iter
    (fun (text, counts, offsets) ->
      check "count at every offset" counts
        (List.init (Utf16.length text + 1) (count text));
      check "column to UTF-16 offset" offsets
        (List.init (List.length offsets) (find text)))
    [
      (utf8 "😀́a", [ 0; 1; 1; 1; 2 ], [ Some 0; Some 3; Some 4; None ]);
      ( utf8 "a\t\tb",
        [ 0; 1; 4; 8; 9 ],
        [
          Some 0;
          Some 1;
          Some 2;
          Some 2;
          Some 2;
          Some 3;
          Some 3;
          Some 3;
          Some 3;
          Some 4;
          None;
        ] );
      ( utf8 "\t́X",
        [ 0; 4; 5; 6 ],
        [ Some 0; Some 2; Some 2; Some 2; Some 2; Some 3; None ] );
      ( utf8 "\t‍A!",
        [ 0; 4; 5; 5; 6 ],
        [ Some 0; Some 3; Some 3; Some 3; Some 3; Some 4; None ] );
    ];
  let text = utf8 "a\té" in
  check "count to end by default" 5 (Column.count_column ~tab_size text);
  check "count beyond end" 5 (count text max_int);
  check "count with negative limit" 0 (count text (-1));
  check "find with negative column" (Some 0) (find text (-1));
  check "non-strict miss clamps to end" (Some 3)
    (Column.find_column ~tab_size ~column:10 text);
  check "strict miss at empty text" None (find Utf16.empty 1);
  check "find with large tab size" (Some 1)
    (Column.find_column ~tab_size:max_int ~column:max_int (utf8 "\t"));
  expect_invalid "nonpositive tab size" (fun () ->
      Column.count_column ~tab_size:0 text);
  expect_invalid "negative tab size" (fun () ->
      Column.find_column ~tab_size:(-1) ~column:1 text);
  expect_invalid "count would overflow" (fun () ->
      Column.count_column ~tab_size:max_int (utf8 "\ta"))

let normalization () =
  List.iter
    (fun (source, expected) ->
      check "Unicode 17 NFKD" true
        (Utf16.equal expected (Normalize.nfkd source)))
    [
      (utf8 "ÅÅﬀ①", utf8 "A\u{030a}A\u{030a}ff1");
      (utf8 "각가", utf8 "\u{1100}\u{1161}\u{11a8}\u{1100}\u{1161}");
      ( utf8 "A\u{0315}\u{0300}\u{0301}\u{0327}",
        utf8 "A\u{0327}\u{0300}\u{0301}\u{0315}" );
      ( units [ 0x0315; 0xd800; 0x0301; 0x0327; 0xdc00; 0xfb00 ],
        units [ 0x0315; 0xd800; 0x0327; 0x0301; 0xdc00; 0x66; 0x66 ] );
    ]

let casing () =
  List.iter
    (fun (source, expected) ->
      check "ECMAScript lowercase" true
        (Utf16.equal expected (Case.to_lowercase source)))
    [
      (utf8 "ABÇİKẞ𐐀", utf8 "abçi\u{0307}kß𐐨");
      (utf8 "Σ ΣA AΣ AΣ' AΣ'B", utf8 "σ σa aς aς' aσ'b");
      (utf8 "\u{0345}Σ AΣ\u{0345}", utf8 "\u{0345}σ aς\u{0345}");
      ( units [ 0x41; 0xd800; 0x03a3; 0x41; 0x03a3; 0xdc00; 0x42 ],
        units [ 0x61; 0xd800; 0x03c3; 0x61; 0x03c2; 0xdc00; 0x62 ] );
    ];
  List.iter
    (fun (code, expected) ->
      check "Unicode simple case fold" expected (Case.simple_case_fold code))
    [
      (0x0041, 0x0061);
      (0x017f, 0x0073);
      (0x03c2, 0x03c3);
      (0x1e9e, 0x00df);
      (0x00df, 0x00df);
      (0x0130, 0x0130);
      (0x10400, 0x10428);
      (0xd800, 0xd800);
    ]

let uppercase () =
  List.iter
    (fun (source, expected) ->
      check "ECMAScript uppercase" true
        (Utf16.equal expected (Case.to_uppercase source)))
    [
      (Utf16.empty, Utf16.empty);
      (utf8 "UpperCase 123!", utf8 "UPPERCASE 123!");
      (utf8 "Straße ẞ ﬃ", utf8 "STRASSE ẞ FFI");
      (utf8 "iıİi\u{0307}", utf8 "IIİI\u{0307}");
      (utf8 "ΐ\u{0345}σς", utf8 "Ι\u{0308}\u{0301}ΙΣΣ");
      (utf8 "\u{10428}\u{16ebb}", utf8 "\u{10400}\u{16ea0}");
      ( units [ 0x61; 0xd801; 0x62; 0xdc28; 0xd801; 0xdc28; 0xdc00 ],
        units [ 0x41; 0xd801; 0x42; 0xdc28; 0xd801; 0xdc00; 0xdc00 ] );
      ( Utf16.sub (units [ 0xd801; 0xdc28; 0x61; 0xd801; 0xdc28 ]) 1 3,
        units [ 0xdc28; 0x41; 0xd801 ] );
    ]

let () =
  run "UTF-16 packed sequence" packed_sequence;
  run "UTF-8 round-trip" utf8_round_trip;
  run "malformed UTF-8" rejects_invalid_utf8;
  run "surrogate slices" surrogate_slices;
  run "code points" code_points;
  List.iter
    (fun (name, spec) -> run name (fun () -> upstream_cluster spec))
    [
      ("upstream ASCII", "a|b|c|d");
      ("upstream combining marks", "a|é̠|ő|x");
      ("upstream surrogate pairs", "😎|🙉");
      ("upstream joiners and modifiers", "👨‍🎤|💪🏽|👩‍👩‍👧‍👦|❤");
      ("upstream regional indicators", "🇩🇪|🇫🇷|🇪🇸|x|🇮🇹");
    ];
  run "cluster traversal at every offset" cluster_conformance;
  run "extender table" extender_table;
  run "columns" columns;
  run "Unicode 17 normalization" normalization;
  run "ECMAScript lowercase and Unicode simple folding" casing;
  run "ECMAScript uppercase" uppercase
