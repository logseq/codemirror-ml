(* Ported from @codemirror/language test/test-syntax.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_language.Indent
open Codemirror_ml_state
open Lezer_common

let check condition message = if not condition then failwith message
let utf16 = Utf16.of_utf8

let create ?(extensions = []) doc =
  Editor_state.create
    ~doc:(Change_set.String (utf16 doc))
    ~extensions:(Extension.group extensions)
    ()

let tracks_indent_units () =
  List.iter
    (fun (extensions, width, columns, rendered) ->
      let state = create ~extensions "" in
      check (get_state_indent_unit state = width) "Unexpected unit width";
      check
        (Utf16.equal (state_indent_string state ~columns) (utf16 rendered))
        "Unexpected indentation string")
    [
      ([], 2, 4, "    ");
      ([ Facet.of_ indent_unit (utf16 "   ") ], 3, 4, "    ");
      ( [
          Facet.of_ indent_unit (utf16 "\t");
          Facet.of_ Editor_state.tab_size_facet 8;
        ],
        8,
        16,
        "\t\t" );
      ([ Facet.of_ indent_unit (utf16 "　") ], 1, 2, "　　");
    ]

let errors_for_bad_indent_units () =
  List.iter
    (fun value ->
      let extensions = Facet.of_ indent_unit (utf16 value) in
      match Editor_state.create ~extensions () with
      | _ -> failwith "EditorState accepted an invalid indentation unit"
      | exception Invalid_argument message ->
          check
            (String.starts_with ~prefix:"Invalid indent unit" message)
            "Unexpected fault validating indentation")
    [ ""; "\t "; "hello" ]

let service_precedence_and_fallback () =
  let provider f = Facet.of_ indent_service f in
  let by_position _ = function 0 -> Defer | 1 -> Columns 0 | _ -> Inherit in
  let normal _ _ = Columns 9 in
  let state =
    create "abc"
      ~extensions:
        [
          provider normal;
          Precedence.high (provider by_position);
          Facet.of_ indent_unit (utf16 "\t ");
          Precedence.high (Facet.of_ indent_unit (utf16 " "));
        ]
  in
  let unexpected_tree () = failwith "A decided query tried to read the tree" in
  let get = get_indentation_at ~tree:unexpected_tree state in
  check
    (get 0 = Some 9 && get 1 = Some 0 && get 2 = None)
    "Services did not distinguish defer, a zero column, and inheritance";
  check (get_state_indent_unit state = 1) "Unit facet ignored precedence";
  let state = create "abc" ~extensions:[ provider (fun _ _ -> Defer) ] in
  check (get_indentation_at state 0 = Some 0) "Empty-tree root indentation";
  check (get_indentation_at state 1 = None) "Indentation past the empty tree"

let context_columns_and_simulated_breaks () =
  let state = create ("\t😀x yz\n" ^ String.make 120 'a') in
  let override_indentation = function 0 -> Some 2 | 4 -> Some 5 | _ -> None in
  let context =
    Indent_context.create ~simulate_break:4 ~override_indentation state
  in
  let before = Indent_context.line_at ~bias:Before context 4 in
  let after = Indent_context.line_at context 4 in
  check
    (before.from = 0 && Utf16.equal before.text (utf16 "\t😀x"))
    "Wrong line before simulated break";
  check
    (after.from = 4 && Utf16.equal after.text (utf16 " yz"))
    "Wrong line after simulated break";
  check
    (Indent_context.column ~bias:Before context 4 = 4
    && Indent_context.column context 6 = 6
    && Indent_context.line_indent context 4 = 5)
    "Column lookup did not combine tab stops, graphemes, and overrides";
  check
    (Utf16.length (Indent_context.text_after_pos context 8) = 100)
    "Following text exceeded the UTF-16 budget";
  let double =
    Indent_context.create ~simulate_break:4 ~simulate_double_break:true state
  in
  check
    (Utf16.equal (Indent_context.line_at ~bias:Before double 4).text Utf16.empty)
    "Double break did not expose an empty line";
  check
    (Indent_context.simulated_break context = Some 4)
    "Positive simulated break was lost";
  let zero = Indent_context.create ~simulate_break:0 state in
  check
    (Indent_context.simulated_break zero = None
    && Utf16.equal (Indent_context.line_at ~bias:Before zero 0).text Utf16.empty
    )
    "Simulation at zero failed"

let node_type ?strategy ?(props = []) ?skipped ?error name id =
  let props =
    match strategy with
    | None -> props
    | Some value ->
        Node_type.Binding (Node_prop.bind indent_node_prop value) :: props
  in
  Node_type.define ~name ~props ?skipped ?error id

let node type_ length children =
  Tree.make type_ (Array.of_list children) ~length

let child offset type_ length children =
  (offset, Tree.Node (node type_ length children))

let root = Node_type.define ~name:"Root" ~top:true 0

let delimiter_strategies () =
  let doc = "  f(  x,\n     y\n  )" in
  let state = create doc in
  let open_props =
    [ Node_type.Binding (Node_prop.bind Node_prop.closed_by [ ")" ]) ]
  in
  let opener = node_type ~props:open_props "(" 1 in
  let closer = node_type ")" 2 in
  let make ?strategy ?value_strategy () =
    let group = node_type ?strategy "Group" 3 in
    let value = node_type ?strategy:value_strategy "Value" 4 in
    node root 19
      [
        child 3 group 16
          [
            child 0 opener 1 [];
            child 3 value 2 [];
            child 11 value 1 [];
            child 15 closer 1 [];
          ];
      ]
  in
  let automatic = make () in
  let get tree pos = get_indentation_at ~tree:(fun () -> tree) state pos in
  check
    (get automatic 9 = Some 6 && get automatic 16 = Some 3)
    "Automatic opening-content or closing-token alignment";
  let packed =
    let group = node_type "Group" 3 and value = node_type "Value" 4 in
    let types = Node_set.create [| root; opener; closer; group; value |] in
    Tree_buffer.make types
      [| 3; 0; 16; 20; 1; 0; 1; 8; 4; 3; 5; 12; 4; 11; 12; 16; 2; 15; 16; 20 |]
      ~length:16
  in
  let packed = Tree.make root [| (3, Tree.Buffer packed) |] ~length:19 in
  check
    (get packed 9 = Some 6 && get packed 16 = Some 3)
    "Packed nodes changed delimiter alignment";
  let double =
    Indent_context.create ~simulate_break:18 ~simulate_double_break:true state
  in
  check
    (get_indentation ~tree:(fun () -> automatic) double 18 = Some 6)
    "Inferred closing token affected indentation between simulated breaks";
  let explicit =
    make
      ~strategy:(delimited_indent ~align:false ~units:3 ~closing:(utf16 ")") ())
      ()
  in
  check
    (get explicit 9 = Some 8 && get explicit 16 = Some 2)
    "Unaligned explicit delimiter strategy";
  let continuing = make ~value_strategy:Tree_indent_context.continue () in
  check (get continuing 7 = Some 6) "Strategy could not continue to an ancestor";
  let inheriting = make ~value_strategy:(fun _ -> None) () in
  check
    (get inheriting 7 = None)
    "A strategy requesting inheritance was ignored";
  let comment = node_type ~skipped:true "Comment" 5 in
  let group = node_type "Group" 3 in
  let value = node_type "Value" 4 in
  let skipped =
    node root 19
      [
        child 3 group 16
          [
            child 0 opener 1 [];
            child 1 comment 5 [];
            child 11 value 1 [];
            child 15 closer 1 [];
          ];
      ]
  in
  check (get skipped 9 = Some 4) "A skipped node counted as aligned content"

let reference_line_and_continued_strategy () =
  let doc = "  a/*\n    */foo\nbar" in
  let state = create doc in
  let comment = node_type ~skipped:true "Comment" 1 in
  let make strategy =
    let content = node_type ~strategy "Content" 2 in
    node root 19 [ child 3 comment 9 []; child 12 content 7 [] ]
  in
  let get strategy =
    get_indentation_at ~tree:(fun () -> make strategy) state 16
  in
  let except text = Utf16.equal text (utf16 "bar") in
  check (get flat_indent = Some 2) "Base indent used a sibling's interior line";
  check
    (get (continued_indent ~except ~units:3 ()) = Some 2
    && get (continued_indent ~units:3 ()) = Some 8)
    "Continued strategy did not apply its exception or unit count"

let unfinished_and_mounted_syntax () =
  let state = create "{(x\n" in
  let container = node_type ~strategy:(fun _ -> Some 7) "Container" 1 in
  let unfinished =
    node_type ~strategy:Tree_indent_context.continue "Unfinished" 2
  in
  let error = node_type ~error:true "Error" 3 in
  let tree =
    node root 4
      [ child 0 container 4 [ child 1 unfinished 3 [ child 3 error 0 [] ] ] ]
  in
  check
    (get_indentation_at ~tree:(fun () -> tree) state 4 = Some 7)
    "Unfinished nested strategies were lost at the tree end";
  check
    (get_indentation_at ~tree:(fun () -> tree) state 5 = None)
    "Position beyond published tree was indented";
  let state = create "0123456789" in
  let host_type = node_type ~strategy:(fun _ -> Some 13) "Host" 1 in
  let overlay_type =
    node_type "Overlay" 2 ~strategy:(fun context ->
        if Tree_indent_context.pos context = 5 then Some 7
        else Tree_indent_context.continue context)
  in
  let mount : Tree.mount =
    {
      tree = node overlay_type 8 [];
      overlay = Some [ Range.make ~from:1 ~to_:4; Range.make ~from:6 ~to_:9 ];
      parser = Parser_id.create ();
      bracketed = false;
    }
  in
  let host = Tree.with_prop (node host_type 10 []) Tree.mounted mount in
  let tree = node root 10 [ (0, Tree.Node host) ] in
  let get = get_indentation_at ~tree:(fun () -> tree) state in
  check
    (get 5 = Some 7 && get 3 = Some 13)
    "Overlay or host strategy missing from mixed syntax stack"

let cumulative_range_edits () =
  let doc = " x\n\ty\n  \n \n   z\nw" in
  let service context = function
    | 0 -> Columns 4
    | 3 -> Columns (Indent_context.line_indent context 0 + 1)
    | 6 | 9 -> Defer
    | _ -> Inherit
  in
  let state = create doc ~extensions:[ Facet.of_ indent_service service ] in
  let calls = ref 0 in
  let tree () =
    incr calls;
    check (!calls = 1) "Range requested the tree multiple times";
    node root (String.length doc) []
  in
  let changes = indent_range ~tree state ~from:1 ~to_:11 in
  let actual =
    Change_set.apply changes (Editor_state.doc state) |> Text.to_string
  in
  check
    (Utf16.equal actual (utf16 "    x\n     y\n\n\n   z\nw"))
    "Range failed to accumulate indentation while preserving inherited lines";
  let empty = indent_range state ~from:2 ~to_:1 in
  check
    (Change_set.is_empty empty)
    "A reversed indentation range changed the document"

let upstream_cases =
  [ (44, tracks_indent_units); (59, errors_for_bad_indent_units) ]

let () =
  List.iter (fun (_, run) -> run ()) upstream_cases;
  service_precedence_and_fallback ();
  context_columns_and_simulated_breaks ();
  delimiter_strategies ();
  reference_line_and_continued_strategy ();
  unfinished_and_mounted_syntax ();
  cumulative_range_edits ();
  print_endline "EditorState and Lezer indentation tests passed"
