(* Adapted from @lezer/markdown 1.8.2, test/test-markdown.ts and
   test/test-extension.ts, at 8d0600bd5aaf3b16c54399c0c19aa833079a9534.
   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. See LICENSE. *)

open Lezer_common
open Markdown_test_support
module Markdown = Lezer_markdown

let annotated_cases parser cases =
  List.map
    (fun (name, spec) ->
      ( name,
        fun () ->
          let doc, expected = parse_spec parser ~name spec in
          compare_tree (parse parser doc) expected ))
    cases

let custom_behavior_cases =
  [
      ( "Doesn't get confused by tabs indenting a list item",
        fun () ->
          let doc = text " - a\n\t\tb" in
          let tree = parse Markdown.parser doc in
          if Tree.length tree > Input.Text.length doc then
            failwith "Wrong tree length" );
      ( "Parses horizontal rules when setext headers are disabled",
        fun () ->
          let parser =
            Markdown.configure Markdown.parser
              (Markdown.config ~remove:[ "SetextHeading" ] ())
          in
          let tree = parse_string parser "abc\n---" in
          equal_string "tree" "Document(Paragraph,HorizontalRule)"
            (Tree.to_string tree) );
  ]

let custom_cases =
  let annotated = annotated_cases Markdown.parser Markdown_specs.custom in
  List.take 4 annotated @ custom_behavior_cases @ List.drop 4 annotated

let extension_cases =
  let abbreviations =
    [
      ("Th", "Strikethrough");
      ("tm", "StrikethroughMark");
      ("TB", "Table");
      ("TH", "TableHeader");
      ("TR", "TableRow");
      ("TC", "TableCell");
      ("tb", "TableDelimiter");
      ("T", "Task");
      ("t", "TaskMarker");
      ("Sub", "Subscript");
      ("sub", "SubscriptMark");
      ("Sup", "Superscript");
      ("sup", "SuperscriptMark");
      ("ji", "Emoji");
    ]
  in
  let parser =
    Markdown.configure Markdown.parser
      (Markdown.Extensions
         [
           Markdown.gfm;
           Markdown.subscript;
           Markdown.superscript;
           Markdown.emoji;
         ])
  in
  List.map
    (fun (name, spec, remove) ->
      ( name,
        fun () ->
          let doc, expected =
            parse_spec ~local_abbreviations:abbreviations parser ~name spec
          in
          let configured =
            match remove with
            | [] -> parser
            | _ -> Markdown.configure parser (Markdown.config ~remove ())
          in
          compare_tree (parse configured doc) expected ))
    Markdown_specs.extensions

let run () =
  let commonmark_failures =
    run_cases ~suite:"CommonMark spec" ~expected:649
      (annotated_cases Markdown.parser Markdown_specs.commonmark)
  in
  let custom_failures =
    run_cases ~suite:"Custom Markdown tests" ~expected:9 custom_cases
  in
  let extension_failures =
    run_cases ~suite:"Extension" ~expected:53 extension_cases
  in
  let incremental_failures = Markdown_incremental.run () in
  if
    commonmark_failures + custom_failures + extension_failures
    + incremental_failures
    > 0
  then failwith "Pinned @lezer/markdown suite failed"
