(* Adapted from @lezer/markdown test/test-nesting.ts (MIT).
   See the pinned package and revision in the language inventory. *)

open Lezer_common

type parsers = { base : Parser.t; nested : Parser.t }

let parse ?ranges parser doc =
  Parser.parse ?ranges parser (Input.of_text (Input.Text.of_utf8 doc))

let mounts tree =
  let cursor = Tree.cursor tree in
  let rec next acc =
    if not (Tree.Tree_cursor.next cursor) then List.rev acc
    else
      let node = Tree.Tree_cursor.node cursor in
      match Tree.Syntax_node.prop node Tree.mounted with
      | None -> next acc
      | Some mount ->
          let start = Tree.Syntax_node.from node in
          let ranges = Option.get mount.overlay in
          let absolute =
            List.map (fun (range : Range.t) -> (start + range.from, start + range.to_)) ranges
          in
          next ((Tree.to_string mount.tree, absolute) :: acc)
  in
  next []

let test doc expected parsers =
  let expected =
    List.map (fun (repr, ranges) -> ("Document(" ^ repr ^ ")", ranges)) expected
  in
  if mounts (parse parsers.nested doc) <> expected then
    failwith "Unexpected Markdown mount trees or ranges"

let disjoint parsers =
  let ranges =
    List.map (fun (from, to_) -> Range.make ~from ~to_) [ (2, 6); (8, 9); (11, 13); (15, 17) ]
  in
  let tree = parse ~ranges parsers.base "==foo\n==\n==ba==r\n==" in
  let top = Tree.top_node tree in
  let span node =
    let node = Option.get node in
    (Tree.Syntax_node.from node, Tree.Syntax_node.to_ node)
  in
  if Tree.to_string tree <> "Document(Paragraph,Paragraph)"
     || Tree.length tree <> 15
     || span (Tree.Syntax_node.first_child top) <> (0, 3)
     || span (Tree.Syntax_node.last_child top) <> (9, 14) then
    failwith "Unexpected Markdown tree for disjoint ranges"

let cases =
  [
    ("Code parsing / parses HTML blocks",
     test "\nParagraph\n\n<div id=x>\n  Hello &amp; goodbye\n</div>"
       [ ("Element(OpenTag(StartTag,TagName,Attribute(AttributeName,Is,UnquotedAttributeValue),EndTag),Text,EntityReference,Text,CloseTag(StartCloseTag,TagName,EndTag))",
          [ (12, 51) ]) ]);
    ("Code parsing / parses inline HTML",
     test "Paragraph with <em>inline tags</em> in it."
       [ ("Element(OpenTag(StartTag,TagName,EndTag))", [ (15, 19) ]);
         ("CloseTag(StartCloseTag,TagName,EndTag)", [ (30, 35) ]) ]);
    ("Code parsing / parses indented code",
     test "\nParagraph.\n\n    <!doctype html>\n    Hi\n"
       [ ("DoctypeDecl,Text", [ (17, 33); (37, 39) ]) ]);
    ("Code parsing / parses fenced code",
     test "\nOkay\n\n~~~\n<p>\n  Hey\n</p>\n~~~"
       [ ("Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag))",
          [ (11, 25) ]) ]);
    ("Code parsing / allows gaps in fenced code",
     test "\n- >~~~\n  ><!doctype html>\n  >yay\n  > ~~~"
       [ ("DoctypeDecl,Text", [ (11, 27); (30, 33) ]) ]);
    ("Code parsing / passes fenced code info",
     test "\n~~~html\n&raquo;\n~~~\n\n~~~python\nFalse\n~~~"
       [ ("EntityReference", [ (9, 16) ]) ]);
    ("Code parsing / can parse disjoint ranges", disjoint);
  ]

let run ~base ~nested =
  let parsers = { base; nested } in
  List.iter
    (fun (title, check) ->
      try check parsers
      with Failure error -> failwith (title ^ ": " ^ error))
    cases
