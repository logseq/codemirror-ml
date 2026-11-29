(* Adapted from @lezer/markdown 1.8.2, test/test-incremental.ts, at
   8d0600bd5aaf3b16c54399c0c19aa833079a9534.
   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. See LICENSE. *)

open Lezer_common
open Markdown_test_support
module Markdown = Lezer_markdown

let doc1 =
  "\n\
   Header\n\
   ---\n\
   One **two**\n\
   three *four*\n\
   five.\n\n\
   > Start of quote\n\
   >\n\
   > 1. Nested list\n\
   >\n\
   > 2. More content\n\
   >    inside the [list][link]\n\
   >\n\
   >    Continued item\n\
   >\n\
   >    ~~~\n\
   >    Block of code\n\
   >    ~~~\n\
   >\n\
   > 3. And so on\n\n\
   [link]: /ref\n\
   [another]: /one\n\
   And a final paragraph.\n\
  \  ***  \n\
   The end.\n"

type change = { from : int; to_ : int; insert : string }

let edit ?to_ ?(insert = "") from =
  { from; to_ = Option.value to_ ~default:from; insert }

type state = { doc : string; tree : Tree.t; fragments : Fragment.t list }

let base ?fragments ?ranges doc =
  parse_string ?fragments ?ranges Markdown.parser doc

let state_start doc =
  let tree = base doc in
  { doc; tree; fragments = Fragment.add_tree tree }

(* The incremental documents contain only ASCII, so byte offsets and UTF-16
   offsets coincide. Clamp the endpoints like JavaScript String.slice. *)
let slice doc from to_ =
  let length = String.length doc in
  let index at = if at < 0 then max 0 (length + at) else min length at in
  let from = index from and to_ = index to_ in
  String.sub doc from (max 0 (to_ - from))

let state_update ?(reparse = true) state changes =
  let doc, _, changed =
    List.fold_left
      (fun (doc, offset, changed) { from; to_; insert } ->
        let insert_length = String.length insert in
        let updated =
          slice doc 0 from ^ insert ^ slice doc to_ (String.length doc)
        in
        let change =
          Fragment.
            {
              from_a = from - offset;
              to_a = to_ - offset;
              from_b = from;
              to_b = from + insert_length;
            }
        in
        (updated, offset + insert_length - (to_ - from), change :: changed))
      (state.doc, 0, []) changes
  in
  let fragments =
    Fragment.apply_changes ~min_gap:2 state.fragments (List.rev changed)
  in
  if reparse then
    let tree = base ~fragments doc in
    { doc; tree; fragments = Fragment.add_tree ~fragments tree }
  else { doc; tree = Tree.empty; fragments }

let state1 = lazy (state_start doc1)

module Tree_identity = Hashtbl.Make (struct
  type t = Tree.t

  let equal = ( == )
  let hash = Tree.identity_hash
end)

let iter_descendants f tree =
  let cursor = Tree.cursor tree in
  while Tree_cursor.next cursor do
    f cursor
  done

let overlap a b =
  let in_a = Tree_identity.create 16 in
  iter_descendants
    (fun cursor ->
      Option.iter
        (fun tree -> Tree_identity.replace in_a tree ())
        (Tree_cursor.tree cursor))
    a;
  let shared = ref 0 and sharing_to = ref 0 in
  iter_descendants
    (fun cursor ->
      match Tree_cursor.tree cursor with
      | Some tree
        when Tree_identity.mem in_a tree
             && Node_type.matches (Tree_cursor.node_type cursor) (Name "Block")
             && Tree_cursor.from cursor >= !sharing_to ->
          shared := !shared + Tree_cursor.to_ cursor - Tree_cursor.from cursor;
          sharing_to := Tree_cursor.to_ cursor
      | _ -> ())
    b;
  int_of_float
    (floor
       ((float_of_int !shared *. 100. /. float_of_int (Tree.length b)) +. 0.5))

let check_change ?(reuse = 10) changes =
  let previous = Lazy.force state1 in
  let state = state_update previous changes in
  compare_tree state.tree (base state.doc);
  if reuse <> 0 then
    greater_than "reuse percentage" reuse (overlap state.tree previous.tree)

let rec finish parse =
  match Partial_parse.advance parse with
  | Done tree -> tree
  | More -> finish parse

let start_parse doc =
  Parser.start_parse
    (Markdown.as_parser Markdown.parser)
    (Input.of_text (text doc))

let range from to_ = Range.make ~from ~to_
let first node = require_node (Syntax_node.first_child node)
let last node = require_node (Syntax_node.last_child node)
let repeat n str = String.concat "" (List.init n (fun _ -> str))

let random_changes () =
  (* Park–Miller with Schrage's method keeps intermediates in signed 32 bits
     and replays the same edits on native OCaml and Melange. *)
  let random = ref 0x1e2e in
  let r n =
    let next =
      (16_807 * (!random mod 127_773)) - (2_836 * (!random / 127_773))
    in
    random := if next > 0 then next else next + 2_147_483_647;
    let sample = float_of_int !random /. 2_147_483_647. in
    int_of_float (floor (sample *. float_of_int n))
  in
  let r_str len =
    let chars = "\n>x-" in
    String.init len (fun _ -> chars.[r (String.length chars)])
  in
  let length = ref (String.length doc1) in
  for _ = 1 to 20 do
    let count = 1 + r 4 in
    let range_from = ref 0 in
    let changes =
      List.init count (fun i ->
          let remaining = float_of_int (!length - !range_from) in
          let range_to =
            !range_from
            + int_of_float (floor (remaining /. float_of_int (count - i)))
          in
          let from = !range_from + r (range_to - !range_from - 1) in
          let to_ =
            if r 2 = 1 then from else from + r (min (range_to - from) 20)
          in
          let replacement = r 3 in
          let insert =
            if replacement = 0 && from <> to_ then ""
            else if replacement = 1 then "\n\n"
            else r_str (r 5 + 1)
          in
          length := !length + String.length insert - (to_ - from);
          range_from := to_ + String.length insert;
          edit ~to_ ~insert from)
    in
    check_change ~reuse:0 changes
  done

let cases =
  [
    ( "can produce the proper tree",
      fun () ->
        let start = Lazy.force state1 in
        let state = state_update start [ edit ~to_:29 ~insert:"bears" 24 ] in
        compare_tree state.tree start.tree );
    ( "reuses nodes from the previous parse",
      fun () ->
        let start = Lazy.force state1 in
        let state = state_update start [ edit ~to_:29 ~insert:"bears" 24 ] in
        greater_than "reuse percentage" 80 (overlap start.tree state.tree) );
    ( "can reuse content for a change in a block context",
      fun () ->
        let start = Lazy.force state1 in
        let state = state_update start [ edit ~to_:99 ~insert:"monkeys" 92 ] in
        compare_tree state.tree start.tree;
        greater_than "reuse percentage" 20 (overlap start.tree state.tree) );
    ( "can handle deleting a quote mark",
      fun () -> check_change [ edit ~to_:83 82 ] );
    ( "can handle adding to a quoted block",
      fun () -> check_change [ edit ~insert:"> " 37; edit ~insert:"> " 45 ] );
    ( "can handle a change in a post-linkref paragraph",
      fun () -> check_change [ edit ~to_:251 249 ] );
    ( "can handle a change in a paragraph-adjacent linkrefs",
      fun () -> check_change [ edit ~to_:231 230 ] );
    ( "can deal with multiple changes applied separately",
      fun () ->
        let start = Lazy.force state1 in
        let partial = state_update ~reparse:false start [ edit ~to_:191 190 ] in
        let state = state_update partial [ edit ~insert:"hi\n\nyou" 30 ] in
        compare_tree state.tree (base state.doc);
        greater_than "reuse percentage" 20 (overlap state.tree start.tree) );
    ( "works when a change happens directly after a block",
      fun () -> check_change [ edit ~to_:167 150 ] );
    ( "works when a change deletes a blank line after a paragraph",
      fun () -> check_change [ edit ~to_:213 207 ] );
    ( "doesn't get confused by removing paragraph-breaking markup",
      fun () -> check_change [ edit ~to_:265 264 ] );
    ("survives random changes", random_changes);
    ( "can handle large documents",
      fun () ->
        let doc = repeat 50 doc1 in
        let state = state_start doc in
        let next =
          state_update state [ edit ~insert:"a\n\nb" (String.length doc lsr 1) ]
        in
        greater_than "reuse percentage" 90 (overlap state.tree next.tree) );
    ( "properly re-parses a continued indented code block",
      fun () ->
        let start =
          state_start
            "\n\
             One paragraph to create a bit of string length here\n\n\
            \    Code\n\
            \    Block\n\n\n\n\
             Another paragraph that is long enough to create a fragment\n"
        in
        let state = state_update start [ edit ~insert:"    " 76 ] in
        compare_tree state.tree (base state.doc) );
    ( "properly re-parses a continued list",
      fun () ->
        let start =
          state_start
            "\n\
             One paragraph to create a bit of string length here\n\n\
            \ * List\n\n\n\n\
             More content\n\n\
             Another paragraph that is long enough to create a fragment\n"
        in
        let state = state_update start [ edit ~insert:" * " 65 ] in
        compare_tree state.tree (base state.doc) );
    ( "can recover from incremental parses that stop in the middle of a list",
      fun () ->
        let doc =
          "\n\
           1. I am a list item with ***some* emphasized\n\
          \   content inside** and the parser hopefully stops\n\
          \   parsing after me.\n\n\
           2. Oh no the list continues.\n"
        in
        let partial = start_parse doc in
        ignore (Partial_parse.advance partial);
        let pos = Partial_parse.parsed_pos partial in
        less_than "parsed position" (String.length doc) pos;
        Partial_parse.stop_at partial pos;
        let tree = finish partial in
        let state =
          state_update { doc; tree; fragments = Fragment.add_tree tree } []
        in
        equal_int "last node start" 1
          (Syntax_node.from (last (Tree.top_node state.tree))) );
    ( "preserves nested list containers when resuming a partial parse",
      fun () ->
        let body =
          "- Parent\n  - Bullet\n\n  99. Number\n"
          ^ "  1000. Next\n        continuation\n\n  - Again\n  - [ ] Task"
        in
        let docs =
          "> - a\n>   - b\n> \n>   1. d\n>   - c\n\nz"
          :: List.map
               (fun prefix ->
                 "prefix\n\n"
                 ^ String.concat "\n"
                     (List.map (( ^ ) prefix) (String.split_on_char '\n' body))
                 ^ "\n\nend")
               [ ""; "> "; "> > " ]
        in
        List.iter
          (fun doc ->
            let complete = base doc in
            for at = 1 to String.length doc - 1 do
              let partial = start_parse doc in
              Partial_parse.stop_at partial at;
              let tree = finish partial in
              compare_tree
                (base ~fragments:(Fragment.add_tree ~partial:true tree) doc)
                complete
            done)
          docs );
    ( "can reuse list items",
      fun () ->
        let start = state_start (repeat 100 " - List item\n") in
        let state = state_update start [ edit ~to_:19 18 ] in
        greater_than "reuse percentage" 80 (overlap start.tree state.tree) );
    ( "can reuse regular blocks before a continuable block",
      fun () ->
        let start =
          state_start (repeat 50 "A reusable paragraph\n\n" ^ "- etc\n\n")
        in
        let state =
          state_update start [ edit ~insert:"x" (String.length start.doc) ]
        in
        greater_than "reuse percentage" 85 (overlap start.tree state.tree) );
    ( "returns a tree starting at the first range",
      fun () ->
        let result = base ~ranges:[ range 5 8 ] "foo\n\nbar" in
        equal_string "tree" "Document(Paragraph)" (Tree.to_string result);
        equal_int "tree length" 3 (Tree.length result);
        equal_int "child position" 0 (fst (Tree.child result 0)) );
    ( "Allows gaps in the input",
      fun () ->
        let doc =
          "\nThe first X *y* X<\n\n>X paragraph.\n\n - And *a X<*>X list*\n"
        in
        let tree =
          base ~ranges:[ range 0 11; range 12 17; range 23 46; range 51 58 ] doc
        in
        equal_string "tree"
          "Document(Paragraph(Emphasis(EmphasisMark,EmphasisMark)),BulletList(ListItem(ListMark,Paragraph(Emphasis(EmphasisMark,EmphasisMark)))))"
          (Tree.to_string tree);
        equal_int "tree length" (String.length doc) (Tree.length tree);
        let top = Tree.top_node tree in
        let first_paragraph = first top in
        equal_string "first node name" "Paragraph"
          (Syntax_node.name first_paragraph);
        equal_int "first node start" 1 (Syntax_node.from first_paragraph);
        equal_int "first node end" 34 (Syntax_node.to_ first_paragraph);
        let last_paragraph = last (last (last top)) in
        let emphasis = last last_paragraph in
        equal_string "last paragraph name" "Paragraph"
          (Syntax_node.name last_paragraph);
        equal_int "last paragraph start" 39 (Syntax_node.from last_paragraph);
        equal_int "last paragraph end" 57 (Syntax_node.to_ last_paragraph);
        equal_string "emphasis name" "Emphasis" (Syntax_node.name emphasis);
        equal_int "emphasis start" 43 (Syntax_node.from emphasis);
        equal_int "emphasis end" 57 (Syntax_node.to_ emphasis) );
    ( "can reuse nodes at the end of the document",
      fun () ->
        let doc =
          "* List item\n\n~~~js\nfunction foo() {\n  return false\n}\n~~~\n"
        in
        let tree = base doc in
        let pos = 11 in
        let doc2 =
          slice doc 0 pos ^ "\n* " ^ slice doc pos (String.length doc)
        in
        let fragments =
          Fragment.apply_changes (Fragment.add_tree tree)
            [
              Fragment.
                { from_a = pos; to_a = pos; from_b = pos; to_b = pos + 3 };
            ]
        in
        let tree2 = base ~fragments doc2 in
        let last_tree tree = Syntax_node.tree (last (Tree.top_node tree)) in
        if not (Option.equal ( == ) (last_tree tree2) (last_tree tree)) then
          failwith "The last subtree was not reused" );
    ( "places reused nodes at the right position when there are gaps before them",
      fun () ->
        let doc = " {{}}\nb\n{{}}" in
        let ast1 = base ~ranges:[ range 0 1; range 5 8 ] doc in
        let fragments =
          Fragment.apply_changes (Fragment.add_tree ast1)
            [ Fragment.{ from_a = 0; to_a = 0; from_b = 0; to_b = 1 } ]
        in
        let ast2 =
          base ~fragments ~ranges:[ range 0 2; range 6 9 ] (" " ^ doc)
        in
        equal_string "tree" "Document(Paragraph)" (Tree.to_string ast2);
        let paragraph = first (Tree.top_node ast2) in
        equal_int "paragraph start" 7 (Syntax_node.from paragraph);
        equal_int "paragraph end" 8 (Syntax_node.to_ paragraph) );
    ( "can reuse anonymous grouping nodes",
      fun () ->
        let state = state_start (repeat 100 "blah\n\n") in
        let anonymous = Tree_identity.create 16 in
        let iterate tree f =
          Tree.iterate tree
            ~mode:(Tree.mode ~include_anonymous:true ~exclude_buffers:true ())
            ~enter:(fun node ->
              if Node_type.is_anonymous (Tree_cursor.node_type node) then
                Option.iter f (Tree_cursor.tree node);
              true)
        in
        iterate state.tree (fun tree -> Tree_identity.replace anonymous tree ());
        let next = state_update state [ edit ~insert:"x" 303 ] in
        compare_tree next.tree (base next.doc);
        let found = ref false in
        iterate next.tree (fun tree ->
            if Tree_identity.mem anonymous tree then found := true);
        if not !found then failwith "Expected a reused anonymous grouping node"
    );
    ( "avoids building highly unbalanced trees for repeated appends",
      fun () ->
        let rec depth tree =
          1
          + Array.fold_left
              (fun deepest (_, child) ->
                max deepest
                  (match child with
                  | Tree.Node child -> depth child
                  | Buffer _ -> 1))
              0 (Tree.children tree)
        in
        let state = ref (state_start "") in
        for _ = 1 to 100 do
          state :=
            state_update !state
              [ edit ~insert:"abc\n\n" (String.length !state.doc) ]
        done;
        less_than "tree depth" 6 (depth !state.tree) );
    ( "doesn't get confused by lookahead from an extension",
      fun () ->
        let parser = Markdown.configure Markdown.parser Markdown.gfm in
        let doc = repeat 122 "x" ^ "\n\na\na|\n-|" in
        ignore (parse_string parser doc);
        let at = String.index doc '-' in
        let doc = slice doc 0 at ^ slice doc (at + 1) (String.length doc) in
        let fragments =
          Fragment.apply_changes
            (Fragment.add_tree (parse_string parser doc))
            [ Fragment.{ from_a = at; to_a = at + 1; from_b = at; to_b = at } ]
        in
        let tree = parse_string ~fragments parser doc in
        equal_string "tree"
          (Tree.to_string (parse_string parser doc))
          (Tree.to_string tree) );
  ]

let run () = run_cases ~suite:"Markdown incremental parsing" ~expected:26 cases
