module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Merge = Codemirror_merge.Merge
module Chunk = Codemirror_merge.Chunk

let text s = State.Text.of_string (State.Utf16.of_utf8 s)
let check condition message = if not condition then failwith message

let state ?side ?chunks ~head doc =
  let extensions =
    Option.to_list
      (Option.map
         (fun chunks ->
           State.State_field.init Merge.chunks_field (fun _ -> chunks))
         chunks)
    @ Option.to_list
        (Option.map
           (fun side ->
             State.Facet.of_ Merge.config
               {
                 side;
                 sibling = None;
                 highlight_changes = true;
                 mark_gutter = true;
                 override_chunk = None;
               })
           side)
  in
  State.Editor_state.create ~doc:(Text doc)
    ~selection:(State.Editor_selection.single head)
    ~extensions:(State.Extension.group extensions)
    ()

let navigate command state expected =
  let emitted = ref None in
  let handled =
    command ~state ~dispatch:(fun transaction -> emitted := Some transaction)
  in
  match (!emitted, expected) with
  | None, None -> check (not handled) "no command without a destination"
  | Some transaction, Some (from, to_) ->
      check handled "the command was handled";
      check
        (State.Transaction.is_user_event transaction "select.byChunk")
        "navigation annotation";
      let cursor =
        State.Editor_selection.main
          (State.Transaction.new_selection transaction)
      in
      check
        (State.Selection_range.is_empty cursor
        && State.Selection_range.head cursor = from)
        "cursor moved to the chunk start";
      let target =
        State.Transaction.effects transaction
        |> List.find_map (State.State_effect.get View.Scroll_target.effect_key)
        |> Option.get
      in
      check
        (State.Selection_range.anchor target.range = to_
        && State.Selection_range.head target.range = from)
        "scroll range goes from the raw end to the start"
  | _ -> failwith "unexpected Merge command result"

let navigation () =
  let a = text "one 😀\nstart\nhello\nmiddle\nlast"
  and b = text "one 😀\nNEW\nhello\nmiddle\nfin" in
  let chunks = Chunk.build a b in
  let earlier, later =
    match chunks with
    | [ earlier; later ] -> (earlier, later)
    | _ -> assert false
  in
  let next = Merge.go_to_next_chunk and previous = Merge.go_to_previous_chunk in
  let b_state ~head = state ~side:Merge.B ~chunks ~head b in
  check (earlier.from_b = 7) "the astral text counts as two UTF-16 units";
  navigate next (b_state ~head:earlier.from_b) (Some (later.from_b, later.to_b));
  navigate next
    (b_state ~head:later.from_b)
    (Some (earlier.from_b, earlier.to_b));
  navigate previous
    (b_state ~head:earlier.from_b)
    (Some (later.from_b, later.to_b));
  navigate previous
    (b_state ~head:later.from_b)
    (Some (earlier.from_b, earlier.to_b));
  navigate previous
    (b_state ~head:(earlier.to_b + 1))
    (Some (earlier.from_b, earlier.to_b));
  let a_state = state ~side:Merge.A ~chunks ~head:earlier.to_a a in
  navigate next a_state (Some (later.from_a, later.to_a));
  navigate next (state ~head:0 b) None;
  let single = state ~side:Merge.B ~chunks:[ earlier ] ~head:earlier.to_b b in
  navigate next single None;
  navigate previous single None

let cases = [ ("Merge navigation wraps across the selected side", navigation) ]

let run () =
  List.iter (fun (_, run) -> run ()) cases;
  Printf.printf "merge navigation: %d tests passed\n%!" (List.length cases)
