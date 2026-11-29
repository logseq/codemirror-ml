open Lezer_common

let check message ok = if not ok then failwith message
let equal_units a b = List.equal Int.equal (Array.to_list a) (Array.to_list b)

let test_utf16 () =
  let text = Input.Text.of_utf8 "A\240\159\152\128\r\n" in
  let input = Input.of_text text in
  check "length counts UTF-16 code units" (Input.length input = 5);
  let check_slice from to_ units wtf8 =
    let slice = Input.read input ~from ~to_ in
    check "slice preserves UTF-16 code units"
      (equal_units (Input.Text.to_code_units slice) units);
    check "slice preserves exact WTF-8 bytes" (Input.Text.to_wtf8 slice = wtf8)
  in
  check_slice 1 3 [| 0xd83d; 0xde00 |] "\240\159\152\128";
  check_slice 1 2 [| 0xd83d |] "\237\160\189";
  check_slice 2 3 [| 0xde00 |] "\237\184\128";
  check_slice (-2) 10 [| 13; 10 |] "\r\n";
  check_slice 3 2 [||] "";
  let chunk = Input.chunk input ~from:2 in
  check "a chunk can start at the low surrogate"
    (Input.Text.get chunk 0 = 0xde00);
  check "the EOF chunk is empty"
    (Input.Text.length (Input.chunk input ~from:5) = 0);
  let lone = Input.Text.of_wtf8 "\237\184\128x\237\160\189" in
  check "WTF-8 input accepts isolated low and high surrogates"
    (equal_units (Input.Text.to_code_units lone) [| 0xde00; 120; 0xd83d |]);
  let units = Input.Text.to_code_units lone in
  let copy = Input.Text.of_code_units units in
  units.(0) <- 0;
  check "code-unit input owns an immutable copy" (Input.Text.get copy 0 = 0xde00);
  check "strict UTF-8 rejects surrogate encodings"
    (match Input.Text.of_utf8 "\237\184\128" with
    | exception Invalid_argument _ -> true
    | _ -> false)

let test_fragments make_tree =
  let open Fragment in
  let tree = make_tree 1000 in
  let original = Fragment.add_tree ~partial:true tree in
  let changes =
    [
      { Fragment.from_a = 200; to_a = 220; from_b = 200; to_b = 207 };
      { Fragment.from_a = 300; to_a = 310; from_b = 287; to_b = 300 };
    ]
  in
  check "no changes preserve the entire collection"
    (Fragment.apply_changes original [] == original);
  (match Fragment.apply_changes original changes with
  | [ before; after ] ->
      check "change cuts the leading piece and opens its end"
        (before.from = 0 && before.to_ = 200 && before.offset = 0
       && (not before.open_start) && before.open_end && before.tree == tree);
      check "short gap is skipped and the trailing piece uses the final delta"
        (after.from = 300 && after.to_ = 990 && after.offset = 10
       && after.open_start && after.open_end && after.tree == tree)
  | _ -> failwith "expected two surviving fragments");
  let prior = Fragment.add_tree ~fragments:original (make_tree 200) in
  check "adding a shorter tree retains earlier fragments extending beyond it"
    (match (prior, original) with
    | [ fresh; retained ], [ old ] ->
        fresh.to_ = 200 && (not fresh.open_end) && retained == old
    | _ -> false)

let test_parser make_tree =
  let input = Input.of_text (Input.Text.of_utf8 "a\240\159\152\128") in
  let tree = make_tree 3 in
  let fragments = Fragment.add_tree tree in
  let ranges_seen = ref [] in
  let parser =
    Parser.create (fun input _fragments ranges ->
        ranges_seen := ranges;
        let parsed_pos = ref 0 in
        let stop = ref (Input.length input) in
        Partial_parse.create
          ~advance:(fun () ->
            if !parsed_pos >= !stop then Partial_parse.Done tree
            else (
              incr parsed_pos;
              if !parsed_pos >= !stop then Partial_parse.Done tree
              else Partial_parse.More))
          ~parsed_pos:(fun () -> !parsed_pos)
          ~stop_at:(fun pos -> stop := pos))
  in
  let wrapper_input = ref None in
  let wrapped =
    Parser.with_wrapper parser (fun inner input fragments ranges ->
        wrapper_input := Some (input, fragments, ranges);
        inner)
  in
  let partial = Parser.start_parse ~fragments wrapped input in
  check "parser identity is stable across parses"
    (Parser_id.equal (Parser.id parser) (Parser.id parser));
  check "a wrapped parser has its own reuse identity"
    (not (Parser_id.equal (Parser.id parser) (Parser.id wrapped)));
  check "a wrapper sees the document, fragments, and default full range"
    (match !wrapper_input with
    | Some (seen_input, seen_fragments, [ { Range.from = 0; to_ = 3 } ]) ->
        seen_input == input && seen_fragments == fragments
    | _ -> false);
  check "progress can be observed between advances"
    (match Partial_parse.advance partial with
    | Partial_parse.More -> Partial_parse.parsed_pos partial = 1
    | Partial_parse.Done _ -> false);
  check "a parse has no stop before its first stop request"
    (Partial_parse.stopped_at partial = None);
  Partial_parse.stop_at partial 3;
  Partial_parse.stop_at partial 2;
  check "a parse cannot move its stop later"
    (match Partial_parse.stop_at partial 3 with
    | exception Invalid_argument _ ->
        Option.equal Int.equal (Partial_parse.stopped_at partial) (Some 2)
    | () -> false);
  check "advance returns the tree when reaching the lowered stop"
    (match Partial_parse.advance partial with
    | Partial_parse.Done done_tree ->
        done_tree == tree && Partial_parse.parsed_pos partial = 2
    | Partial_parse.More -> false);
  ignore (Parser.start_parse ~ranges:[] parser input);
  check "an explicit empty range list parses the zero-width range at the start"
    (match !ranges_seen with
    | [ { Range.from = 0; to_ = 0 } ] -> true
    | _ -> false);
  let ranges = [ Range.make ~from:0 ~to_:1; Range.make ~from:2 ~to_:3 ] in
  check "a synchronous parse advances to completion over the specified ranges"
    (Parser.parse ~ranges parser input == tree);
  check "disjoint ranges retain their absolute UTF-16 positions"
    (match !ranges_seen with
    | [ { Range.from = 0; to_ = 1 }; { Range.from = 2; to_ = 3 } ] -> true
    | _ -> false)

let run ~make_tree =
  test_utf16 ();
  test_fragments make_tree;
  test_parser make_tree
