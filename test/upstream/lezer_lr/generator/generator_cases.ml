open Lezer_common
open Lezer_lr
open Generator_support

let properties =
  [
    ("closedBy", fun node -> Node_type.prop node Node_prop.closed_by);
    ("openedBy", fun node -> Node_type.prop node Node_prop.opened_by);
    ("group", fun node -> Node_type.prop node Node_prop.group);
    ( "isolate",
      fun node ->
        Node_type.prop node Node_prop.isolate
        |> Option.map (function
          | Node_prop.Ltr -> [ "ltr" ]
          | Node_prop.Rtl -> [ "rtl" ]
          | Node_prop.Auto -> [ "auto" ]) );
    ( "tag",
      fun node -> Node_type.prop node tag |> Option.map (fun value -> [ value ])
    );
  ]

let check_example (test : example) () =
  let parser = Generator_parse_cases.grammar test.grammar in
  let parser =
    Parse.configure ~strict:test.strict ?top:test.top ?dialect:test.dialect
      parser
  in
  let tree = parse parser test.text in
  check_tree test.tree tree;
  let spans = Buffer.create (String.length test.spans) in
  Tree.iterate tree ~enter:(fun node ->
      Printf.bprintf spans "%d-%d %s\n" (Tree_cursor.from node)
        (Tree_cursor.to_ node) (Tree_cursor.name node);
      true);
  equal_string "node spans" test.spans (Buffer.contents spans);
  let actual =
    Parse.node_set parser |> Node_set.types |> Array.to_list
    |> List.concat_map (fun node ->
        properties
        |> List.filter_map (fun (key, get) ->
            Option.map
              (fun values -> (Node_type.id node, key, values))
              (get node)))
  in
  if actual <> test.properties then
    let show props =
      props
      |> List.map (fun (id, key, values) ->
          let values = List.map (Printf.sprintf "%S") values in
          Printf.sprintf "%d.%s=[%s]" id key (String.concat "; " values))
      |> String.concat ", "
    in
    failwith
      (Printf.sprintf "node properties: expected %s, got %s"
         (show test.properties) (show actual))

let () =
  let examples =
    List.map
      (fun (test : example) -> (test.name, check_example test))
      Generator_data.examples
  in
  let tests =
    Generator_parse_cases.cases @ Generator_mixed_cases.cases @ examples
  in
  let failures =
    List.filter_map
      (fun (name, run) ->
        try
          run ();
          None
        with error ->
          Printf.eprintf "FAIL %s: %s\n%!" name (Printexc.to_string error);
          Some name)
      tests
  in
  let total = List.length tests and failed = List.length failures in
  Printf.printf "%d/%d Lezer generator runtime cases passed\n%!"
    (total - failed) total;
  if failed > 0 then exit 1
