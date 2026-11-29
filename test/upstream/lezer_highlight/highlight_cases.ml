open Lezer_common
open Codemirror_ml_lezer_highlight.Highlight
module Expected = Oracle_expected
module Utf16 = Codemirror_unicode.Utf16

let check label condition = if not condition then failwith label

let expect_list label show expected actual =
  if expected <> actual then
    failwith
      (Printf.sprintf "%s\nExpected:\n%s\nActual:\n%s" label
         (String.concat "\n" (List.map show expected))
         (String.concat "\n" (List.map show actual)))

let show_option = function
  | None -> "None"
  | Some value -> Printf.sprintf "%S" value

let expect_strings label = expect_list label Fun.id
let expect_classes label = expect_list label show_option

let need = function
  | Some value -> value
  | None -> failwith "missing fixture node"

let names tags = String.concat "," (List.map Tag.to_string tags)

let test_vocabulary () =
  let tags =
    Tags.
      [
        comment;
        line_comment;
        block_comment;
        doc_comment;
        name;
        variable_name;
        type_name;
        tag_name;
        property_name;
        attribute_name;
        class_name;
        label_name;
        namespace;
        macro_name;
        literal;
        string;
        doc_string;
        character;
        attribute_value;
        number;
        integer;
        float;
        bool;
        regexp;
        escape;
        color;
        url;
        keyword;
        self;
        null;
        atom;
        unit;
        modifier;
        operator_keyword;
        control_keyword;
        definition_keyword;
        module_keyword;
        operator;
        deref_operator;
        arithmetic_operator;
        logic_operator;
        bitwise_operator;
        compare_operator;
        update_operator;
        definition_operator;
        type_operator;
        control_operator;
        punctuation;
        separator;
        bracket;
        angle_bracket;
        square_bracket;
        paren;
        brace;
        content;
        heading;
        heading1;
        heading2;
        heading3;
        heading4;
        heading5;
        heading6;
        content_separator;
        list;
        quote;
        emphasis;
        strong;
        link;
        monospace;
        strikethrough;
        inserted;
        deleted;
        changed;
        invalid;
        meta;
        document_meta;
        annotation;
        processing_instruction;
      ]
  in
  let show (name, hierarchy, cls) =
    Printf.sprintf "%s [%s] %s" name hierarchy (show_option cls)
  in
  let style = Highlighter.style Highlighter.class_ in
  expect_list "built-in tag vocabulary and class fallback" show
    Expected.vocabulary
    (List.map
       (fun tag ->
         ( Tag.to_string tag,
           String.concat " " (List.map Tag.to_string (Tag.specificity tag)),
           style [ tag ] ))
       tags);
  let modifiers =
    Tags.
      [
        ("definition", definition);
        ("constant", constant);
        ("function", function_);
        ("standard", standard);
        ("local", local);
        ("special", special);
      ]
  in
  expect_list "built-in modifiers" show Expected.modifiers
    (List.map
       (fun (name, modifier) ->
         let tag = modifier Tags.variable_name in
         (name, Tag.to_string tag, style [ tag ]))
       modifiers);
  expect_classes "modified and multi-tag CSS classes" Expected.special_classes
    Tags.
      [
        style [ definition property_name ];
        style [ special doc_string ];
        style [ definition (local variable_name) ];
        style [ special variable_name; keyword; doc_comment ];
      ]

let define ?name ?parent () =
  match Tag.define ?name ?parent () with
  | Ok tag -> tag
  | Error `Modified_parent -> failwith "unexpected modified parent"

let test_tag_matching () =
  let root = define ~name:"root" () in
  let child = define ~name:"child" ~parent:root () in
  let same_name = define ~name:"child" ~parent:root () in
  let a = Tag.define_modifier ~name:"a" () in
  let b = Tag.define_modifier ~name:"b" () in
  let c = Tag.define_modifier ~name:"c" () in
  let d = Tag.define_modifier ~name:"d" () in
  let unnamed = Tag.define_modifier () in
  let anon = define () in
  let all = d (c (b (a child))) in
  let reordered = a (b (d (c child))) in
  let order = Tag.compare child same_name
  and reverse_order = Tag.compare same_name child in
  check "tag name does not determine identity"
    ((not (Tag.equal child same_name))
    && ((order < 0 && reverse_order > 0) || (order > 0 && reverse_order < 0)));
  check "anonymous names"
    (Tag.to_string anon = "?" && Tag.to_string (unnamed anon) = "?");
  check "anonymous modifier changes identity"
    (not (Tag.equal (unnamed anon) anon));
  check "modifier interning"
    (Tag.equal all reordered
    && Tag.equal all (c all)
    && Tag.compare all reordered = 0);
  check "separately created modifiers can have the same name"
    (not (Tag.equal (a root) (Tag.define_modifier ~name:"a" () root)));
  check "modified tags cannot be parents"
    (match Tag.define ~parent:all () with
    | Error `Modified_parent -> true
    | Ok _ -> false);
  expect_strings "modifier subsets precede the subsets of each ancestor"
    Expected.specificity
    (List.map Tag.to_string (Tag.specificity all));
  let style = Highlighter.style in
  expect_classes "tag highlighter precedence and empty classes"
    Expected.class_matching
    [
      style
        (Highlighter.of_tags ~all:"all"
           [
             ([ root ], "old");
             ([ root; Tags.number ], "fallback");
             ([ child ], "");
             ([ a root ], "parent-a");
             ([ b child ], "child-b");
             ([ c child ], "child-c");
           ])
        [ all; a child; child; Tags.float; Tags.float; Tags.invalid ];
      style
        (Highlighter.of_tags ~all:""
           [ ([ root ], "base"); ([ a root ], "a"); ([ a root ], "") ])
        [ a root ];
      style (Highlighter.of_tags ~all:"" []) [ root ];
      style (Highlighter.of_tags []) [ root ];
    ]

let rules selectors =
  match style_tags selectors with
  | Ok source -> source
  | Error _ -> failwith "unexpected invalid style selector"

let branch kind length children =
  Tree.make kind
    (Array.of_list
       (List.map (fun (from, child) -> (from, Tree.Node child)) children))
    ~length

let leaf kind length = branch kind length []
let doc = Node_type.define ~name:"Doc" ~top:true 0

let node_style sources context name groups =
  let props = [ Node_type.Binding (Node_prop.bind Node_prop.group groups) ] in
  let kind = Node_type.define ~name ~props 1 in
  let kind =
    Node_set.get (Node_set.extend (Node_set.create [| doc; kind |]) sources) 1
  in
  let tree =
    List.fold_right
      (fun name child -> branch (Node_type.define ?name 2) 1 [ (0, child) ])
      context (leaf kind 1)
  in
  let rec bottom node =
    match Syntax_node.first_child node with
    | Some child -> bottom child
    | None -> node
  in
  let describe =
    Option.map (fun (style : style) ->
        let mode =
          if style.opaque then "opaque"
          else if style.inherit_ then "inherit"
          else "normal"
        in
        mode ^ ":" ^ names style.tags)
  in
  let node = bottom (Tree.top_node tree) in
  let result = describe (get_style_tags node) in
  let cursor_result =
    describe (get_cursor_style_tags (Syntax_node.cursor node))
  in
  check "cursor and node selectors agree" (cursor_result = result);
  result

let test_selectors () =
  let source =
    rules
      Tags.
        [
          (" Tok  Other ", [ variable_name ]);
          ("Box/Tok/...", [ strong; emphasis ]);
          ("A/Tok", [ number ]);
          ("*/Tok", [ string ]);
          ("A/B/Tok", [ escape ]);
          ("A/*/Tok!", [ keyword ]);
          ({|"/" "!" "*" "..."|}, [ punctuation ]);
          ({|"a\"b" "\u004a"|}, [ operator ]);
          ("Group", [ bool ]);
          ("Secondary", [ null ]);
          ("NoTag", []);
        ]
  in
  expect_classes "selector depth, modes, quotes, names and groups"
    Expected.selectors
    (List.map
       (fun (parents, name, groups) ->
         node_style [ source ] parents name groups)
       [
         ([], "Tok", []);
         ([ Some "A" ], "Tok", []);
         ([ Some "X" ], "Tok", []);
         ([ Some "A"; Some "B" ], "Tok", []);
         ([ Some "A"; Some "C" ], "Tok", []);
         ([ Some "A"; None; Some "B" ], "Tok", []);
         ([ Some "Box" ], "Tok", []);
         ([], "Other", []);
         ([], "/", []);
         ([], "!", []);
         ([], "*", []);
         ([], "...", []);
         ([], "a\"b", []);
         ([], "J", []);
         ([], "Other", [ "Group"; "Secondary" ]);
         ([], "Grouped", [ "Group"; "Secondary" ]);
         ([], "Grouped", [ "Secondary"; "Group" ]);
         ([], "NoTag", []);
         ([], "Unknown", []);
       ]);
  let first =
    rules
      Tags.
        [
          ("Tok", [ variable_name ]);
          ("A/Tok", [ number ]);
          ("B/Tok", [ comment ]);
        ]
  in
  let second =
    rules
      Tags.
        [ ("Tok", [ string ]); ("A/Tok", [ regexp ]); ("*/B/Tok", [ escape ]) ]
  in
  expect_classes "precedence across separately applied sources"
    Expected.combined_selectors
    (List.map
       (fun parents ->
         node_style [ first; second ] (List.map Option.some parents) "Tok" [])
       [ []; [ "A" ]; [ "B" ]; [ "Q"; "B" ]; [ "X" ] ]);
  List.iter
    (fun selector ->
      check
        ("expected invalid selector " ^ selector)
        (Result.is_error (style_tags [ (selector, [ Tags.name ]) ])))
    [ "/A"; "A//Tok"; "A!rest"; "A/"; "A/*"; {|""|}; {|"\q"|}; {|"two words"|} ]

let span from to_ cls = Printf.sprintf "%d..%d:%s" from to_ cls
let collect trace event = trace := event :: !trace

let spans ?from ?to_ tree highlighter =
  let trace = ref [] in
  highlight_tree ?from ?to_
    ~put_style:(fun f t c -> collect trace (span f t c))
    tree [ highlighter ];
  List.rev !trace

let traversal_types =
  Node_set.create
    [|
      doc;
      Node_type.define ~name:"Group" 1;
      Node_type.define ~name:"Word" 2;
      Node_type.define ~name:"Opaque" 3;
      Node_type.define ~name:"Normal" 4;
      Node_type.define ~name:"Muted" 5;
    |]
  |> fun types ->
  Node_set.extend types
    [
      rules
        Tags.
          [
            ("Group/...", [ name ]);
            ("Word", [ keyword ]);
            ("Opaque!", [ meta ]);
            ("Normal", [ string ]);
            ("Muted!", [ invalid ]);
          ];
    ]

let word = Node_set.get traversal_types 2

let traversal_style =
  Highlighter.of_tags
    Tags.
      [
        ([ name ], "P"); ([ keyword ], "W"); ([ meta ], "O"); ([ string ], "N");
      ]

let test_traversal () =
  let word_branch = branch word 2 [ (0, leaf word 1) ] in
  let tail = branch Node_type.none 2 [ (0, word_branch) ] in
  let packed =
    Tree_buffer.make traversal_types
      [|
        1;
        0;
        16;
        36;
        2;
        1;
        3;
        8;
        2;
        3;
        5;
        12;
        3;
        6;
        9;
        20;
        2;
        7;
        8;
        20;
        4;
        9;
        12;
        28;
        2;
        10;
        11;
        28;
        5;
        13;
        15;
        36;
        2;
        13;
        14;
        36;
      |]
      ~length:16
  in
  let packed_tree =
    Tree.make doc [| (1, Buffer packed); (18, Node tail) |] ~length:20
  in
  let cursor = Tree.cursor packed_tree in
  check "packed word fixture"
    (Tree_cursor.first_child cursor
    && Tree_cursor.first_child cursor
    && Option.is_none (Tree_cursor.tree cursor));
  check "packed cursor matches the word selector"
    (match get_cursor_style_tags cursor with
    | Some { tags = [ tag ]; opaque = false; inherit_ = false } ->
        Tag.equal tag Tags.keyword
    | _ -> false);
  let kind = Node_set.get traversal_types in
  let group =
    branch (kind 1) 16
      [
        (1, leaf word 2);
        (3, leaf word 2);
        (6, branch (kind 3) 3 [ (1, leaf word 1) ]);
        (9, branch (kind 4) 3 [ (1, leaf word 1) ]);
        (13, branch (kind 5) 2 [ (0, leaf word 1) ]);
      ]
  in
  let unpacked_tree = branch doc 20 [ (1, group); (18, tail) ] in
  List.iter
    (fun (storage, tree) ->
      expect_strings
        (storage ^ " inherited, normal, opaque and joined spans")
        Expected.packed_spans
        (spans tree traversal_style);
      expect_strings
        (storage ^ " clipped spans")
        Expected.clipped_spans
        (spans ~from:3 ~to_:11 tree traversal_style);
      expect_strings (storage ^ " empty range") Expected.empty_spans
        (spans ~from:4 ~to_:4 tree traversal_style))
    [ ("packed", packed_tree); ("unpacked", unpacked_tree) ]

let test_scoped_tag_matcher () =
  let trace = ref [] in
  let scope kind =
    collect trace ("scope:" ^ Node_type.name kind);
    false
  in
  let scoped =
    Highlighter.of_tags ~scope [ ([ Tags.keyword ], "scope-pass") ]
  in
  let empty = Highlighter.of_tags ~all:"" [] in
  List.iter
    (fun tree ->
      highlight_tree
        ~put_style:(fun f t c -> collect trace (span f t c))
        tree [ empty; scoped; empty ])
    [ branch doc 1 [ (0, leaf word 1) ]; leaf word 1 ];
  expect_strings
    "tag highlighter scope applies only to top nodes and empty classes are \
     skipped"
    Expected.scoped_tag_matcher (List.rev !trace)

let test_mounts () =
  let source =
    rules
      Tags.
        [
          ("Doc/...", [ name ]);
          ("Host/...", [ meta ]);
          ("Outer", [ comment ]);
          ("Token", [ keyword ]);
        ]
  in
  let kind ?top id name =
    Node_type.define ~name ?top ~props:[ Source source ] id
  in
  let outer_doc = Node_type.extend doc [ source ] in
  let host = kind 1 "Host" and outer = kind 2 "Outer" in
  let inner = kind ~top:true 3 "Inner"
  and replacement = kind ~top:true 4 "Replacement" in
  let token = kind 5 "Token" in
  let mounted_host length mount =
    let body = branch host length [ (0, leaf outer length) ] in
    Tree.with_prop body Tree.mounted mount
  in
  let overlay_tree = branch inner 8 [ (0, leaf token 8) ] in
  let replacement_tree = branch replacement 4 [ (0, leaf token 4) ] in
  let overlay = Range.[ make ~from:2 ~to_:5; make ~from:8 ~to_:10 ] in
  let host_tree =
    branch outer_doc 21
      [
        ( 2,
          mounted_host 12
            {
              tree = overlay_tree;
              overlay = Some overlay;
              parser = Parser_id.create ();
              bracketed = false;
            } );
        ( 15,
          mounted_host 4
            {
              tree = replacement_tree;
              overlay = None;
              parser = Parser_id.create ();
              bracketed = false;
            } );
      ]
  in
  let run from to_ =
    let trace = ref [] in
    let tracked ?scope label pairs =
      let matcher = Highlighter.of_tags pairs in
      let scope =
        Option.map
          (fun accept node ->
            collect trace ("scope:" ^ label ^ ":" ^ Node_type.name node);
            accept node)
          scope
      in
      Highlighter.make ?scope
        ~style:(fun tags ->
          collect trace ("style:" ^ label ^ ":" ^ names tags);
          Highlighter.style matcher tags)
        ()
    in
    let styles =
      [
        tracked "global"
          Tags.
            [
              ([ name ], "doc");
              ([ meta ], "host");
              ([ comment ], "outer");
              ([ keyword ], "token");
            ];
        tracked ~scope:(( == ) outer_doc) "outer"
          [ ([ Tags.comment ], "outer-only") ];
        tracked
          ~scope:(fun node -> node == inner || node == replacement)
          "inner"
          [ ([ Tags.keyword ], "inner-only") ];
      ]
    in
    highlight_tree ~from ~to_
      ~put_style:(fun f t c -> collect trace (span f t c))
      host_tree styles;
    List.rev !trace
  in
  expect_strings "overlay and replacement scopes, styles and callback order"
    Expected.mounted_trace (run 3 16);
  expect_strings "selection ends at the overlay boundary"
    Expected.overlay_boundary_trace (run 3 4)

let test_highlight_code () =
  let code =
    Utf16.of_code_units
      [|
        0x61;
        0xD83D;
        0xDE00;
        0x0D;
        0x0A;
        0x0A;
        0xD800;
        0x7A;
        0x0A;
        0x62;
        0xDC00;
        0x0D;
        0x0A;
      |]
    |> Result.get_ok
  in
  let tree =
    branch doc 12
      [
        (1, leaf word 4); (6, leaf word 1); (8, leaf word 2); (11, leaf word 1);
      ]
  in
  let run ?from ?to_ () =
    let trace = ref [] in
    let put_text text cls =
      let units =
        Utf16.to_code_units text |> Array.to_list |> List.map string_of_int
      in
      collect trace ("text:" ^ cls ^ ":" ^ String.concat "," units)
    in
    highlight_code ?from ?to_ ~put_text
      ~put_break:(fun () -> collect trace "break")
      code tree [ traversal_style ];
    List.rev !trace
  in
  expect_strings "highlightCode LF, CRLF and surrogate callback chunks"
    Expected.code_trace (run ());
  expect_strings "highlightCode clipping inside an astral character"
    Expected.clipped_code_trace (run ~from:2 ~to_:11 ())

let () =
  test_vocabulary ();
  test_tag_matching ();
  test_selectors ();
  test_traversal ();
  test_scoped_tag_matcher ();
  test_mounts ();
  test_highlight_code ()
