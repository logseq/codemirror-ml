(* Adapted from @lezer/markdown 1.8.2, test/compare-tree.ts and test/spec.ts,
   at 8d0600bd5aaf3b16c54399c0c19aa833079a9534.
   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. See LICENSE. *)

open Lezer_common

let text = Input.Text.of_wtf8

let parse ?fragments ?ranges parser doc =
  Parser.parse ?fragments ?ranges
    (Lezer_markdown.as_parser parser)
    (Input.of_text doc)

let parse_string ?fragments ?ranges parser doc =
  parse ?fragments ?ranges parser (text doc)

let equal_int label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %d, got %d" label expected actual)

let equal_string label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let greater_than label limit actual =
  if actual <= limit then
    failwith (Printf.sprintf "%s: expected %d > %d" label actual limit)

let less_than label limit actual =
  if actual >= limit then
    failwith (Printf.sprintf "%s: expected %d < %d" label actual limit)

let require_node = function
  | Some node -> node
  | None -> failwith "Expected a child node"

let compare_tree actual expected =
  let a = Tree.cursor actual and b = Tree.cursor expected in
  let mismatch message =
    failwith
      (Printf.sprintf "%s\n  %s\n  %s" message (Tree.to_string actual)
         (Tree.to_string expected))
  in
  let rec compare () =
    let name = Tree_cursor.name a in
    if Tree_cursor.node_type a != Tree_cursor.node_type b then
      mismatch
        (Printf.sprintf "Node type mismatch (%s vs %s)" name
           (Tree_cursor.name b));
    let start_a = Tree_cursor.from a and start_b = Tree_cursor.from b in
    if start_a <> start_b then
      mismatch
        (Printf.sprintf "Start pos mismatch for %s: %d vs %d" name start_a
           start_b);
    let end_a = Tree_cursor.to_ a and end_b = Tree_cursor.to_ b in
    if end_a <> end_b then
      mismatch
        (Printf.sprintf "End pos mismatch for %s: %d vs %d" name end_a end_b);
    let next_a = Tree_cursor.next a in
    let next_b = Tree_cursor.next b in
    if next_a <> next_b then mismatch "Tree size mismatch";
    if next_a then compare ()
  in
  compare ()

let abbreviations =
  [
    ("CB", "CodeBlock");
    ("FC", "FencedCode");
    ("Q", "Blockquote");
    ("HR", "HorizontalRule");
    ("BL", "BulletList");
    ("OL", "OrderedList");
    ("LI", "ListItem");
    ("H1", "ATXHeading1");
    ("H2", "ATXHeading2");
    ("H3", "ATXHeading3");
    ("H4", "ATXHeading4");
    ("H5", "ATXHeading5");
    ("H6", "ATXHeading6");
    ("SH1", "SetextHeading1");
    ("SH2", "SetextHeading2");
    ("HB", "HTMLBlock");
    ("PI", "ProcessingInstructionBlock");
    ("CMB", "CommentBlock");
    ("LR", "LinkReference");
    ("P", "Paragraph");
    ("Esc", "Escape");
    ("Ent", "Entity");
    ("BR", "HardBreak");
    ("Em", "Emphasis");
    ("St", "StrongEmphasis");
    ("Ln", "Link");
    ("Al", "Autolink");
    ("Im", "Image");
    ("C", "InlineCode");
    ("HT", "HTMLTag");
    ("CM", "Comment");
    ("Pi", "ProcessingInstruction");
    ("h", "HeaderMark");
    ("q", "QuoteMark");
    ("l", "ListMark");
    ("L", "LinkMark");
    ("e", "EmphasisMark");
    ("c", "CodeMark");
    ("cI", "CodeInfo");
    ("cT", "CodeText");
    ("LT", "LinkTitle");
    ("LL", "LinkLabel");
  ]

let is_word unit =
  (unit >= 0x30 && unit <= 0x39)
  || (unit >= 0x41 && unit <= 0x5A)
  || (unit >= 0x61 && unit <= 0x7A)
  || unit = 0x5F

let parse_spec ?(local_abbreviations = []) parser ~name spec =
  let node_set = Lezer_markdown.node_set parser in
  let types = Node_set.types node_set in
  let type_id label =
    let node_name =
      match List.assoc_opt label local_abbreviations with
      | Some name -> name
      | None -> Option.value (List.assoc_opt label abbreviations) ~default:label
    in
    Array.find_opt (fun node -> Node_type.name node = node_name) types
    |> Option.map Node_type.id
  in
  let spec = text spec in
  let length = Input.Text.length spec in
  let at = Input.Text.get spec in
  let doc = Array.make length 0 in
  let invalid pos =
    failwith (Printf.sprintf "Invalid node opening mark at %d in %s" pos name)
  in
  let rec word_end pos =
    if pos < length && is_word (at pos) then word_end (pos + 1) else pos
  in
  let rec scan pos doc_length buffer_size buffer stack =
    if pos = length then (
      if stack <> [] then failwith ("Unclosed node in " ^ name);
      let tree =
        Tree_build.build ~length:doc_length ~node_set
          ~top_id:(Option.get (type_id "Document"))
          (Flat (Array.of_list (List.rev buffer)))
      in
      (Input.Text.of_code_units (Array.sub doc 0 doc_length), tree))
    else
      match at pos with
      | 0x7B -> (
          let start = pos + 1 in
          let stop = word_end start in
          if stop = start || stop >= length || at stop <> 0x3A then invalid pos;
          let label =
            Input.Text.slice spec ~from:start ~to_:stop |> Input.Text.to_wtf8
          in
          match type_id label with
          | None -> invalid pos
          | Some id ->
              scan (stop + 1) doc_length buffer_size buffer
                ((id, doc_length, buffer_size) :: stack))
      | 0x7D -> (
          match stack with
          | [] ->
              failwith
                (Printf.sprintf "Mismatched node close mark at %d in %s" pos
                   name)
          | (id, from, start) :: rest ->
              let next_size = buffer_size + 4 in
              let buffer =
                (next_size - start) :: doc_length :: from :: id :: buffer
              in
              scan (pos + 1) doc_length next_size buffer rest)
      | unit ->
          doc.(doc_length) <- unit;
          scan (pos + 1) (doc_length + 1) buffer_size buffer stack
  in
  scan 0 0 0 [] []

let run_cases ~suite ~expected cases =
  equal_int (suite ^ " case count") expected (List.length cases);
  let passed =
    List.fold_left
      (fun passed (name, test) ->
        match test () with
        | () -> passed + 1
        | exception error ->
            Printf.eprintf "%s / %s: %s\n%!" suite name
              (Printexc.to_string error);
            passed)
      0 cases
  in
  Printf.printf "%d/%d pinned @lezer/markdown %s cases passed\n%!" passed
    expected suite;
  expected - passed
