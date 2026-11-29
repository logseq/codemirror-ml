open Codemirror_ml_state
module History = Codemirror_ml_commands.History

let apply command state =
  let result = ref None in
  if not (command ~state ~dispatch:(fun tr -> result := Some (Transaction.state tr))) then
    failwith "History benchmark command was unavailable";
  Option.get !result

let rec repeat count f state =
  if count = 0 then state else repeat (count - 1) f (f state)

let run ~now_ms ~collect ~retained_bytes ?allocated_bytes () =
  Printf.printf "mode,edits,depth,edit_ms,replay_ms,allocated_bytes_per_edit,retained_bytes\n%!";
  let benchmark mode count =
    (* Setup uses a one-million-unit document. Each isolated edit replaces a
       single unit, keeping document size fixed while growing history. *)
    let config = History.configure ~min_depth:(if mode = "bounded" then 100 else count) () in
    let state = Editor_state.create
        ~doc:(Change_set.String (Utf16.of_utf8 (String.make 1_000_000 'a')))
        ~extensions:(History.history ~config ()) () in
    let edit state =
      Editor_state.update state [Transaction.spec
          ~changes:(Change_set.Edit { from = 500_000; to_ = Some 500_001;
            insert = Some (String (Utf16.of_utf8 "x")) })
          ~annotations:[Annotation.of_ History.isolate_history Full;
            Annotation.of_ Transaction.time 2000.] ()]
      |> Transaction.state
    in
    ignore (repeat 1_000 edit state);
    collect ();
    let baseline = retained_bytes () in
    let allocated_before = Option.map (fun get -> get ()) allocated_bytes in
    let started = now_ms () in
    let state = repeat count edit state in
    let edit_ms = now_ms () -. started in
    let allocated = match allocated_bytes, allocated_before with
      | Some get, Some before -> Printf.sprintf "%.0f" ((get () -. before) /. float count)
      | _ -> ""
    in
    collect ();
    let retained = retained_bytes () -. baseline in
    let depth = History.undo_depth state in
    if (mode = "bounded" && (depth < 100 || depth > 120))
       || (mode = "deep" && depth <> count) then
      failwith "Unexpected history depth";
    let started = now_ms () in
    let state = state |> repeat depth (apply History.undo) |> repeat depth (apply History.redo) in
    let replay_ms = now_ms () -. started in
    if Text.length (Editor_state.doc state) <> 1_000_000
       || History.undo_depth state <> depth || History.redo_depth state <> 0 then
      failwith "History replay failed";
    Printf.printf "%s,%d,%d,%.3f,%.3f,%s,%.0f\n%!"
      mode count depth edit_ms replay_ms allocated retained
  in
  List.iter (benchmark "bounded") [1_000; 10_000; 50_000];
  List.iter (benchmark "deep") [1_000; 10_000]
