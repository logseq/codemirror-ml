(* Case titles and inputs from @lezer/xml 1.0.6 test/tags.txt.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT.
   Exact trees and node spans recorded with the pinned upstream parser. *)

open Lezer_common

let lezer_xml_cases =
  [
    ( "tags Self-closing tag",
      ( "<foo/>",
        true,
        "Document(Element(SelfClosingTag(StartTag,TagName,SelfCloseEndTag)))",
        "0:6 0:6 0:6 0:1 1:4 4:6" ) );
    ( "tags Regular tag",
      ( "<foo>bar</foo>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:14 0:14 0:5 0:1 1:4 4:5 5:8 8:14 8:10 10:13 13:14" ) );
    ( "tags Nested tag",
      ( "<a><b>c</b><d/></a>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,EndTag),Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag)),Element(SelfClosingTag(StartTag,TagName,SelfCloseEndTag)),CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:19 0:19 0:3 0:1 1:2 2:3 3:11 3:6 3:4 4:5 5:6 6:7 7:11 7:9 9:10 10:11 11:15 11:15 11:12 12:13 13:15 15:19 15:17 17:18 18:19" ) );
    ( "tags Attribute (double-quote)",
      ( "<a foo=\"bar\"/>",
        true,
        "Document(Element(SelfClosingTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue),SelfCloseEndTag)))",
        "0:14 0:14 0:14 0:1 1:2 3:12 3:6 6:7 7:12 12:14" ) );
    ( "tags Attribute (apostrophe or single-quote)",
      ( "<a foo='bar'/>",
        true,
        "Document(Element(SelfClosingTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue),SelfCloseEndTag)))",
        "0:14 0:14 0:14 0:1 1:2 3:12 3:6 6:7 7:12 12:14" ) );
    ( "tags Multiple attributes (mixed quotes)",
      ( "<a b=\"one\" c='two' d=\"three\" e='four' ></a>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue),Attribute(AttributeName,Is,AttributeValue),Attribute(AttributeName,Is,AttributeValue),Attribute(AttributeName,Is,AttributeValue),EndTag),CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:43 0:43 0:39 0:1 1:2 3:10 3:4 4:5 5:10 11:18 11:12 12:13 13:18 19:28 19:20 20:21 21:28 29:37 29:30 30:31 31:37 38:39 39:43 39:41 41:42 42:43" ) );
    ( "tags Entities",
      ( "<a attr=\"one&amp;two\">&amp;&#67;</a>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue(EntityReference)),EndTag),EntityReference,CharacterReference,CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:36 0:36 0:22 0:1 1:2 3:21 3:7 7:8 8:21 12:17 21:22 22:27 27:32 32:36 32:34 34:35 35:36" ) );
    ( "tags Invalid Entities",
      ( "&amp&;",
        false,
        "Document(\226\154\160,Text,\226\154\160,Text)",
        "0:6 0:1 1:4 4:5 5:6" ) );
    ( "tags Doctype",
      ( "<!doctype html>\010<doc/>",
        true,
        "Document(DoctypeDecl,Text,Element(SelfClosingTag(StartTag,TagName,SelfCloseEndTag)))",
        "0:22 0:15 15:16 16:22 16:22 16:17 17:20 20:22" ) );
    ( "tags Processing instructions",
      ( "<?foo?><bar><?baz?></bar>",
        true,
        "Document(ProcessingInst,Element(OpenTag(StartTag,TagName,EndTag),ProcessingInst,CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:25 0:7 7:25 7:12 7:8 8:11 11:12 12:19 19:25 19:21 21:24 24:25" ) );
    ( "tags Comments",
      ( "<!-- top comment -->\010<element><!-- inner comment --> text</element>\010<!--c--->",
        true,
        "Document(Comment,Text,Element(OpenTag(StartTag,TagName,EndTag),Comment,Text,CloseTag(StartCloseTag,TagName,EndTag)),Text,Comment)",
        "0:77 0:20 20:21 21:67 21:30 21:22 22:29 29:30 30:52 52:57 57:67 57:59 59:66 66:67 67:68 68:77" ) );
    ( "tags Mismatched tag",
      ( "<a></b>",
        false,
        "Document(Element(OpenTag(StartTag,TagName,EndTag),MismatchedCloseTag(StartCloseTag,TagName,EndTag),\226\154\160))",
        "0:7 0:7 0:3 0:1 1:2 2:3 3:7 3:5 5:6 6:7 7:7" ) );
    ( "tags Nested mismatched tag",
      ( "<a><b><c></c></x></a>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,EndTag),Element(OpenTag(StartTag,TagName,EndTag),Element(OpenTag(StartTag,TagName,EndTag),CloseTag(StartCloseTag,TagName,EndTag)),MismatchedCloseTag(StartCloseTag,TagName,EndTag),MissingCloseTag),CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:21 0:21 0:3 0:1 1:2 2:3 3:17 3:6 3:4 4:5 5:6 6:13 6:9 6:7 7:8 8:9 9:13 9:11 11:12 12:13 13:17 13:15 15:16 16:17 17:17 17:21 17:19 19:20 20:21" ) );
    ( "tags Mismatched tag with whitespace",
      ( "<doc>\010  <\010    foo bar=\"10\">\010    blah\010  </oof>\010</doc>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,EndTag),Text,Element(OpenTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue),EndTag),Text,MismatchedCloseTag(StartCloseTag,TagName,EndTag),Text,MissingCloseTag),CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:52 0:52 0:5 0:1 1:4 4:5 5:8 8:46 8:27 8:9 14:17 18:26 18:21 21:22 22:26 26:27 27:39 39:45 39:41 41:44 44:45 45:46 46:46 46:52 46:48 48:51 51:52" ) );
    ( "tags Cdata",
      ( "<doc><![CDATA[ hello ]]]></doc>",
        true,
        "Document(Element(OpenTag(StartTag,TagName,EndTag),Cdata,CloseTag(StartCloseTag,TagName,EndTag)))",
        "0:31 0:31 0:5 0:1 1:4 4:5 5:25 25:31 25:27 27:30 30:31" ) );
  ]

let positions tree =
  let spans = Buffer.create 128 in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length spans > 0 then Buffer.add_char spans ' ';
      Printf.bprintf spans "%d:%d" (Tree_cursor.from node) (Tree_cursor.to_ node);
      true);
  Buffer.contents spans

let equal title expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %s, got %s" title expected actual)

let parse ?(fragments = []) parser text =
  Lezer_lr.Parse.parse ~fragments parser (Input.of_text (Input.Text.of_utf8 text))

let strict_parser = Lezer_lr.Parse.configure ~strict:true Lezer_xml.parser

let run_case (name, (text, strict, expected_tree, expected_spans)) =
  let parser = if strict then strict_parser else Lezer_xml.parser in
  let tree = parse parser text in
  equal name expected_tree (Tree.to_string tree);
  equal (name ^ " UTF-16 spans") expected_spans (positions tree)

let edited_recovery () =
  let parser = Lezer_lr.Parse.configure ~buffer_length:0 Lezer_xml.parser in
  let prefix = "<!-- 😀 --><r>" in
  let document siblings name =
    prefix ^ siblings ^ "<parent><inner>😀</" ^ name ^ "><stable/></parent></r>"
  in
  let original = document "" "wrong" and updated = document "" "inner" in
  let old = parse parser original in
  let fragments =
    Fragment.apply_changes ~min_gap:0 (Fragment.add_tree old)
      [ { from_a = 33; to_a = 38; from_b = 33; to_b = 38 } ]
  in
  let expected =
    "Document(Comment,Element(OpenTag(StartTag,TagName,EndTag),Element(OpenTag(StartTag,TagName,EndTag),Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag)),Element(SelfClosingTag(StartTag,TagName,SelfCloseEndTag)),CloseTag(StartCloseTag,TagName,EndTag)),CloseTag(StartCloseTag,TagName,EndTag)))"
  in
  let spans =
    "0:61 0:11 11:61 11:14 11:12 12:13 13:14 14:57 14:22 14:15 15:21 21:22 22:39 22:29 22:23 23:28 28:29 29:31 31:39 31:33 33:38 38:39 39:48 39:48 39:40 40:46 46:48 48:57 48:50 50:56 56:57 57:61 57:59 59:60 60:61"
  in
  let node_at tree pos = Tree.resolve_inner tree pos |> Syntax_node.name in
  equal "edited recovery begins with mismatched tag" "MismatchedCloseTag" (node_at old 33);
  let edited = parse ~fragments parser updated in
  equal "edited recovery tree" expected (Tree.to_string edited);
  equal "edited recovery UTF-16 spans" spans (positions edited);
  let fresh = parse parser updated in
  equal "edited and fresh tree" (Tree.to_string fresh) (Tree.to_string edited);
  equal "edited and fresh spans" (positions fresh) (positions edited);
  let siblings = String.concat "" (List.init 40 (fun _ -> "<keep/>")) in
  let original = document siblings "wrong" and updated = document siblings "inner" in
  let old = parse parser original in
  let from = 33 + String.length siblings in
  let fragments =
    Fragment.apply_changes ~min_gap:0 (Fragment.add_tree old)
      [ { from_a = from; to_a = from + 5; from_b = from; to_b = from + 5 } ]
  in
  let edited = parse ~fragments parser updated in
  let stable_node tree =
    let node = Tree.resolve_inner tree 17 in
    Syntax_node.parent node |> Option.get |> Syntax_node.parent |> Option.get
  in
  let old_node = stable_node old and new_node = stable_node edited in
  equal "unchanged sibling selected for reuse check" "Element" (Syntax_node.name old_node);
  let old_tree = Option.get (Syntax_node.tree old_node) in
  let new_tree = Option.get (Syntax_node.tree new_node) in
  if old_tree != new_tree then failwith "edited XML failed to reuse an unchanged sibling";
  let fresh = parse parser updated in
  equal "edited reused tree" (Tree.to_string fresh) (Tree.to_string edited);
  equal "edited reused spans" (positions fresh) (positions edited)

let () =
  List.iter run_case lezer_xml_cases;
  edited_recovery ();
  let count = List.length lezer_xml_cases in
  Printf.printf "%d/%d pinned @lezer/xml cases passed; 1 supplemental edited recovery\n%!" count count
