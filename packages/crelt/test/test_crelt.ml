open Crelt

type operation =
  | Create_element of string
  | Set_attribute of string * string
  | Assign_property of string * bool
  | Create_text_node of string
  | Append_child of string

exception Host_failure

let test_order_and_exceptions () =
  let element = ref () in
  let run ?stop_on target expected =
    let trace = ref [] in
    let steps = ref 0 in
    let record_operation operation =
      trace := operation :: !trace;
      let step = !steps in
      incr steps;
      if stop_on = Some step then raise Host_failure
    in
    let on_element actual operation =
      if actual != element then failwith "wrong host element";
      record_operation operation
    in
    let host =
      {
        create_element =
          (fun tag ->
            record_operation (Create_element tag);
            element);
        set_attribute =
          (fun actual name value ->
            on_element actual (Set_attribute (name, value)));
        assign_property =
          (fun actual name value ->
            on_element actual (Assign_property (name, value)));
        create_text_node =
          (fun text ->
            record_operation (Create_text_node text);
            "text:" ^ text);
        append_child =
          (fun actual node -> on_element actual (Append_child node));
      }
    in
    (match
       create host target
         ~attrs:
           [
             ("class", Attribute "selected");
             ("title", Omit);
             ("hidden", Property false);
             ("id", Attribute "");
           ]
         [
           Text "first";
           Children
             [ Empty; Node "existing"; Children [ Text ""; Children [] ] ];
           Text "last";
         ]
     with
    | result ->
        if stop_on <> None then failwith "host failure was swallowed";
        if result != element then failwith "returned a different element"
    | exception Host_failure ->
        if stop_on = None then failwith "unexpected host failure");
    if List.rev !trace <> expected then failwith "unexpected host trace"
  in
  let mutations =
    [
      Set_attribute ("class", "selected");
      Assign_property ("hidden", false);
      Set_attribute ("id", "");
      Create_text_node "first";
      Append_child "text:first";
      Append_child "existing";
      Create_text_node "";
      Append_child "text:";
      Create_text_node "last";
      Append_child "text:last";
    ]
  in
  List.iter
    (fun (target, operations) ->
      run target operations;
      List.iteri
        (fun step _ ->
          run ~stop_on:step target
            (List.filteri (fun i _ -> i <= step) operations))
        operations)
    [
      (Tag "div", Create_element "div" :: mutations);
      (Existing element, mutations);
    ]

let () = test_order_and_exceptions ()
