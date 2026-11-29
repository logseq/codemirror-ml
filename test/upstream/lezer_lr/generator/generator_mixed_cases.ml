(* Nested parsing cases from @lezer/generator/test/test-parse.ts.
   MIT, copyright (C) 2018 Marijn Haverbeke and others. *)
open Lezer_common
open Lezer_lr
open Generator_support
open Generator_parse_cases
module Node = Syntax_node

let nested ?overlay ?(bracketed = false) parser =
  Some { Mix.parser = Parse.as_parser parser; overlay; bracketed }

let wrap ?buffer_length parser nest =
  Parse.configure ?buffer_length ~wrap:(Mix.parse_mixed nest) parser

let blob () = Parse.configure ~buffer_length:10 (grammar "blob")
let node_name = Option.map Node.name

let check_node (name, from, to_) node =
  equal_string "node name" name (Node.name node);
  equal_int (name ^ " start") from (Node.from node);
  equal_int (name ^ " end") to_ (Node.to_ node)

let mix_grammars () =
  let inner = grammar "nested_expression" in
  let outer =
    wrap (grammar "nested_outer") (fun node _ ->
        if Node.name node = "NestContent" then nested ~bracketed:true inner
        else None)
  in
  check_tree
    "O(Bang,Start,I(B(Open,B(Open,Dot,Close),Dot,Close)),End,Start,I(Dot),End)"
    (parse outer "![[((.).)]][[.]]");
  check_tree "O(Start,I(⚠),End)" (parse outer "[[/]]");
  let root = Tree.top_node (parse outer "[[(.)]]") in
  let inner_node = Option.get (Node.child_after root 2) in
  check_node ("I", 2, 5) inner_node;
  let first = Option.get (Node.first_child inner_node) in
  equal_int "nested start" 2 (Node.from first);
  equal_int "nested end" 5 (Node.to_ first);
  check "neutral resolution from outer at bracket boundary"
    (Node.enter root 2 = None);
  check "can enter bracketed mount at boundary"
    (node_name (Node.enter ~mode:(Tree.mode ~enter_bracketed:true ()) root 2)
    = Some "I")

let conditional_nesting () =
  let inner = grammar "script" in
  let outer =
    wrap (grammar "conditional_nesting") (fun node input ->
        if Node.name node <> "Content" then None
        else
          let opening =
            Option.get (Node.first_child (Option.get (Node.parent node)))
          in
          let tag =
            Input.read input ~from:(Node.from opening) ~to_:(Node.to_ opening)
          in
          if Input.Text.to_wtf8 tag = "<script>" then nested inner else None)
  in
  check_tree "T(Tag(Open,Content,Close))" (parse outer "<foo>bar</foo>");
  check_tree "T(Tag(Open,Script,Close))" (parse outer "<script>hello</script>")

let incremental_nesting () =
  let inner = blob () in
  let outer =
    wrap ~buffer_length:10 (grammar "incremental_nesting") (fun node _ ->
        if Node.name node = "Nested" then nested inner else None)
  in
  let base = "hello {bbbb} " in
  let doc =
    repeat 500 base ^ "{" ^ String.make 1000 'b' ^ "} " ^ repeat 500 base
  in
  let offset = (String.length base * 500) + 500 in
  let tree = parse outer doc in
  let fragments =
    Fragment.apply_changes (Fragment.add_tree tree)
      [ change offset offset offset (offset + 3) ]
  in
  let next = parse outer (replace doc offset offset "bbb") ~fragments in
  check_tree (Tree.to_string tree) next;
  check_shared tree next 90

let select_content node =
  if Node.name node = "Content" then Mix.Include else Mix.Skip

let overlays () =
  let inner = blob () in
  let parser = grammar "template" in
  let mix =
    wrap parser (fun node _ ->
        if Node.name node = "Doc" then
          nested ~overlay:(Mix.Predicate select_content) ~bracketed:true inner
        else None)
  in
  let tree = parse mix "foo{{bar}}baz{{bug}}" in
  check_tree "Doc(Content,Dir(Word),Content,Dir(Word))" tree;
  let c1 = Tree.resolve_inner tree 1 in
  check_node ("Blob", 0, 13) c1;
  equal_string "overlay parent" "Doc" (Node.name (Option.get (Node.parent c1)));
  equal_string "resolve second overlay range" "Blob"
    (Node.name (Tree.resolve_inner ~side:Tree.Right tree 10));
  let root = Tree.top_node tree in
  let enter_bracketed = Tree.mode ~enter_bracketed:true () in
  check "normal traversal enters Dir at boundary"
    (node_name (Node.enter ~side:Tree.Right root 3) = Some "Dir");
  let entered =
    Option.get (Node.enter ~side:Tree.Right ~mode:enter_bracketed root 3)
  in
  equal_string "bracketed traversal enters overlay at boundary" "Blob"
    (Tree_cursor.to_string (Node.cursor entered));
  let mix =
    wrap parser (fun node _ ->
        if Node.name node = "Doc" then
          nested ~overlay:(Mix.Ranges [ range 5 7 ]) inner
        else None)
  in
  let tree = parse mix "{{a}}bc{{d}}" in
  check_node ("Blob", 5, 7) (Tree.resolve_inner tree 6);
  check "left traversal reaches preceding Dir"
    (node_name
       (Node.enter ~side:Tree.Left ~mode:enter_bracketed (Tree.top_node tree) 5)
    = Some "Dir")

let empty_mounts () =
  let inner = grammar "empty_inner" in
  let mix =
    wrap (grammar "template") (fun node _ ->
        if Node.name node = "BlockContent" then nested inner else None)
  in
  check_tree "Doc(Content,Block(E),Content,Block(E))" (parse mix "a{%%}b{% %}")

let resolve_stack () =
  let inner = grammar "parens" in
  let mix =
    wrap (grammar "template") (fun node _ ->
        if Node_type.is_top (Node.node_type node) then
          nested ~overlay:(Mix.Predicate select_content) inner
        else None)
  in
  let rec trail (stack : Tree.node_iterator) =
    Node.name stack.node
    :: (match stack.next () with None -> [] | Some next -> trail next)
  in
  List.iter
    (fun parser ->
      let tree = parse parser "(hey{%okay(one)two%}three)!" in
      let expect position names =
        let actual =
          String.concat " " (trail (Tree.resolve_stack tree position))
        in
        equal_string (Printf.sprintf "stack at %d" position) names actual
      in
      expect 12 "Text Group Content BlockContent Block Group T Doc";
      expect 2 "Content Text Group T Doc";
      expect 5 "Text Block Group Doc T")
    [ mix; Parse.configure ~buffer_length:2 mix ]

let reuse_ranges () =
  let queried = ref [] in
  let inner = blob () in
  let overlay node =
    if Node.name node <> "String" then Mix.Skip
    else (
      queried := Node.from node :: !queried;
      Mix.Include)
  in
  let outer =
    wrap ~buffer_length:2 (grammar "range_reuse") (fun node _ ->
        if Node.name node = "Array" then
          nested ~overlay:(Mix.Predicate overlay) inner
        else None)
  in
  let doc =
    " (100) (() [50] 123456789012345678901234 ((['one' \
     123456789012345678901234 (('two'))]) ['three'])) "
  in
  let tree = parse outer doc in
  check_tree
    "Doc(Paren(Number),Paren(Paren,Array(Number),Number,Paren(Paren(Array(String,Number,Paren(Paren(String)))),Array(String))))"
    tree;
  let in_one = Tree.resolve_inner tree 45 in
  check_node ("Blob", 44, 82) in_one;
  check "overlays have no next sibling" (Node.next_sibling in_one = None);
  check "overlays have no previous sibling" (Node.prev_sibling in_one = None);
  equal_string "overlay parent" "Array"
    (Node.name (Option.get (Node.parent in_one)));
  equal_string "second overlay" "Blob" (Node.name (Tree.resolve_inner tree 89));
  let queries () = String.concat "," (List.rev_map string_of_int !queried) in
  equal_string "overlay positions before edit" "44,77,88" (queries ());
  queried := [];
  let next =
    parse outer (replace doc 45 46 "x")
      ~fragments:(fragments tree [ same_change 45 46 ])
  in
  equal_string "overlay positions queried after edit" "44" (queries ());
  check_shared tree next 20

let string_range node = range (Node.from node + 1) (Node.to_ node - 1)

let string_overlay node =
  if Node.name node = "String" then Mix.Range (string_range node) else Mix.Skip

let fragment_offsets () =
  let inner = Parse.configure ~buffer_length:2 (grammar "offset_inner") in
  let outer =
    wrap ~buffer_length:2 (grammar "offset_outer") (fun node _ ->
        if Node.name node = "Templ" then
          nested ~overlay:(Mix.Predicate string_overlay) inner
        else None)
  in
  let doc =
    " 0123456789012345678901234 (['123456789 123456789 12345 stuff' 123456789 \
     (('123456789 123456789 12345 other' 4))] 200)"
  in
  let tree = parse outer doc in
  let prefix = change 0 0 0 2 in
  let tree1 = parse outer ("88" ^ doc) ~fragments:(fragments tree [ prefix ]) in
  let resolve_tree tree position =
    Node.tree (Tree.resolve_inner tree position)
  in
  check "mount in unchanged subtree should be reused"
    (Option.equal ( == ) (resolve_tree tree 50) (resolve_tree tree1 52));
  let tree2 =
    parse outer
      ("88" ^ replace doc 30 31 "")
      ~fragments:(fragments tree [ prefix; change 30 31 32 32 ])
  in
  check_shared tree tree2 20;
  check_shared
    (Option.get (resolve_tree tree 49))
    (Option.get (resolve_tree tree2 50))
    20;
  let other = Tree.resolve_inner ~side:Tree.Right tree2 103 in
  equal_int "word start after edit" 103 (Node.from other);
  equal_int "word end after edit" 108 (Node.to_ other)

let nested_overlays () =
  let inner = blob () in
  let outer overlay =
    wrap ~buffer_length:2 (grammar "nested_overlays") (fun node _ ->
        if Node.name node = "Array" then nested ~overlay:(overlay node) inner
        else None)
  in
  let test parser =
    let tree = parse parser "['x' 100 (['xxx' 20 ('xx')] 'xxx')]" in
    check_node ("Blob", 2, 32) (Tree.resolve_inner ~side:Tree.Right tree 2);
    check_node ("Blob", 12, 24) (Tree.resolve_inner ~side:Tree.Right tree 12)
  in
  test (outer (fun _ -> Mix.Predicate string_overlay));
  test
    (outer (fun root ->
         let rec scan acc node =
           if Node.name node = "String" then string_range node :: acc
           else scan_children acc (Node.first_child node)
         and scan_children acc = function
           | None -> acc
           | Some child ->
               let acc =
                 if Node.name child <> "Array" then scan acc child else acc
               in
               scan_children acc (Node.next_sibling child)
         in
         Mix.Ranges (List.rev (scan [] root))))

let cutoff () =
  let inner = Parse.configure ~buffer_length:2 (grammar "phrase") in
  let parser =
    wrap ~buffer_length:2 (grammar "cutoff_outer") (fun node _ ->
        if Node.name node = "SectionContent" then nested inner else None)
  in
  let doc = "{<" ^ String.make 100 'x' ^ ">}{<xxxx>}" in
  let partial = Parse.start_parse parser (input doc) in
  let rec await_position () =
    if Partial_parse.parsed_pos partial < 50 then
      match Partial_parse.advance partial with
      | More -> await_position ()
      | Done _ -> failwith "parse finished before the stop position was reached"
  in
  await_position ();
  Partial_parse.stop_at partial (Partial_parse.parsed_pos partial);
  let rec finish () =
    match Partial_parse.advance partial with
    | More -> finish ()
    | Done tree -> tree
  in
  let tree = finish () in
  check_tree "Doc(Section(Phrase(⚠)),Section(Phrase(⚠)))" tree;
  let next = parse parser doc ~fragments:(Fragment.add_tree tree) in
  check_tree "Doc(Section(Phrase),Section(Phrase))" next

let cases =
  [
    ("mixed languages/can mix grammars", mix_grammars);
    ("mixed languages/supports conditional nesting", conditional_nesting);
    ( "mixed languages/can parse incrementally across nesting",
      incremental_nesting );
    ("mixed languages/can create overlays", overlays);
    ("mixed languages/adds a mount even for empty nodes", empty_mounts);
    ("mixed languages/can resolve a stack", resolve_stack);
    ("mixed languages/reuses ranges from previous parses", reuse_ranges);
    ("mixed languages/properly handles fragment offsets", fragment_offsets);
    ("mixed languages/supports nested overlays", nested_overlays);
    ( "mixed languages/re-parses cut-off inner parses even if the outer tree \
       was finished",
      cutoff );
  ]
