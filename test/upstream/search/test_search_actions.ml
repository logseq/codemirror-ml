(* Occurrence fixtures from @codemirror/search, test/test-selection-match.ts
   at d1153bef3f36e9576108f928f0bc3251ff7ba4c9.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license. *)

open Codemirror_ml_search
open Search_actions

let span from to_ = { from; to_ }
let selection anchor head = { anchor; head }
let point pos = selection pos pos

let expect name expected actual =
  if expected <> actual then failwith name

let fixture source =
  let document = Buffer.create (String.length source) in
  let ranges = ref [] and anchor = ref None in
  String.iter
    (fun character ->
      let offset = Buffer.length document in
      match character with
      | '|' -> ranges := point offset :: !ranges
      | '<' -> anchor := Some offset
      | '>' ->
        let from = Option.get !anchor in
        ranges := selection from offset :: !ranges;
        anchor := None
      | _ -> Buffer.add_char document character)
    source;
  Buffer.contents document, List.rev !ranges

let slice doc { from; to_ } = String.sub doc from (to_ - from)

let ascii text =
  Search_text.of_code_units (Array.init (String.length text) (fun i -> Char.code text.[i]))

let ascii_matches doc query { from; to_ } =
  let cursor = Search_cursor.create ~nfkd:Fun.id ~from ~to_ ~query:(ascii query) (ascii doc) in
  Seq.unfold
    (fun () ->
      Option.map (fun (match_ : Search_cursor.string_match) -> match_.span, ())
        (Search_cursor.next cursor))
    ()

let ascii_word_at doc position =
  let is_word pos =
    0 <= pos && pos < String.length doc &&
    match doc.[pos] with 'a' .. 'z' -> true | _ -> false
  in
  if not (is_word position || is_word (position - 1)) then None
  else
    let rec before pos = if is_word (pos - 1) then before (pos - 1) else pos in
    let rec after pos = if is_word pos then after (pos + 1) else pos in
    Some (span (before position) (after position))

let run_occurrence source expected =
  let document, ranges = fixture source in
  let expected_document, expected_ranges = fixture expected in
  let change =
    Codemirror_ml_search.Selection_match.next_occurrence
      ~document_length:(String.length document) ~selections:ranges
      ~main:(List.hd ranges) ~slice:(slice document) ~equal:String.equal
      ~word_at:(ascii_word_at document) ~matches:(ascii_matches document)
  in
  let result =
    match change with
    | No_occurrence -> ranges
    | Expand_words selections -> selections
    | Append_secondary { from; to_ } ->
      List.sort (fun a b -> Int.compare a.anchor b.anchor)
        (selection from to_ :: ranges)
  in
  expect ("word selection for " ^ source) (expected_document, expected_ranges)
    (document, result)

let upstream_occurrence_cases =
  [
    "expands to the surrounding word",
    [ "one| two", "<one> two"; "|one two", "<one> two";
      "o|ne two", "<one> two"; "one |two", "one <two>" ];
    "selects the next occurrence",
    [ "<one> one one", "<one> <one> one";
      "<one> <one> two one", "<one> <one> two <one>";
      "one <one> one", "one <one> <one>";
      "one <one> one", "one <one> <one>";
      "one <one> <one>", "<one> <one> <one>";
      "<one> <one> <one>", "<one> <one> <one>" ];
    "matches full words", [ "<one> two onetwo one", "<one> two onetwo <one>" ];
    "matches subwords if a subword is selected",
    [ "<one>two onethree", "<one>two <one>three";
      "<one>two <one> onethree", "<one>two <one> <one>three" ];
  ]

let replacement_grammar () =
  let template = ascii "$$ $& $12 $2 $003 $00 $<a> $9 $999999999999999999999" in
  let unquoted = Search_core.unquote ~literal:false template in
  let units = Search_text.of_code_units in
  let capture text = Some { Search_regexp.text; span = None } in
  let captures = [| capture (ascii "first"); None; capture (units [| 0xD800 |]) |] in
  let matched = units [| 0xD83E; 0xDDEC |] in
  let expanded =
    expand_regex ~unquoted
      { span = span 0 2; matched; captures; named_captures = []; input = matched; input_offset = 0 }
  in
  let expected =
    Search_text.concat
      [ ascii "$ "; matched; ascii " first2 undefined ";
        units [| 0xD800 |]; ascii " $00 $<a> $9 $999999999999999999999" ]
  in
  if not (Search_text.equal expected expanded) then failwith "dollar grammar and UTF-16 captures"

let replacement_plans () =
  let first = { span = span 1 3; precise = true; content = "x" } in
  let second = { span = span 4 6; precise = false; content = "y" } in
  let third = { span = span 7 9; precise = true; content = "z" } in
  let next_match bounds =
    if bounds = span 1 1 then Some first
    else if bounds = first.span then Some second
    else if bounds = span 4 4 then Some second
    else if bounds = second.span then Some third
    else None
  in
  let run = replace_next ~read_only:false ~next_match ~replacement:Fun.id in
  expect "select different match" (Planned { edit = None; next = Some first.span })
    (run ~selected:(span 1 2));
  expect "replace selected match and plan next in original positions"
    (Planned { edit = Some { span = first.span; insert = "x" }; next = Some second.span })
    (run ~selected:first.span);
  expect "advance once beyond imprecise match"
    (Planned { edit = None; next = Some third.span })
    (run ~selected:second.span);
  expect "skip imprecise matches when replacing all"
    [ { span = first.span; insert = "x" }; { span = third.span; insert = "z" } ]
    (replace_all ~read_only:false ~matches:(List.to_seq [ first; second; third ]) ~replacement:Fun.id);
  expect "read-only replace declines without searching" Declined
    (replace_next ~read_only:true ~selected:first.span ~replacement:Fun.id
       ~next_match:(fun _ -> failwith "read-only search"))

let selection_matches_cutoff () =
  let run count =
    let doc = String.make count 'x' in
    select_selection_matches ~document_length:count
      ~selections:[ selection 4 3 ] ~slice:(slice doc) ~matches:(ascii_matches doc)
  in
  expect "1,001 selection matches and original main" (Some (1001, 3))
    (Option.map (fun (ranges, main) -> List.length ranges, main) (run 1001));
  expect "1,002 selection matches declines" None (run 1002)

let () =
  List.iter
    (fun (_, traces) -> List.iter (fun (source, expected) -> run_occurrence source expected) traces)
    upstream_occurrence_cases;
  replacement_grammar ();
  replacement_plans ();
  selection_matches_cutoff ();
  print_endline "Search actions: 4 upstream cases (13 fixtures), 3 supplemental groups"
