module Key = Codemirror_ml_state.Transaction.State_effect

let create count : int Key.t array = Array.init count (fun _ -> Key.create ())
let pack keys = Array.mapi (fun index key -> Key.pack key index) keys

let hit keys values repeats =
  let hits = ref 0 in
  for _ = 1 to repeats do
    for index = 0 to Array.length keys - 1 do
      match Key.project keys.(index) values.(index) with
      | Some value when value = index -> incr hits
      | _ -> failwith "Typed key hit returned the wrong payload"
    done
  done;
  !hits

let miss values repeats =
  let missing : int Key.t = Key.create () in
  let misses = ref 0 in
  for _ = 1 to repeats do
    for index = 0 to Array.length values - 1 do
      match Key.project missing values.(index) with
      | None -> incr misses
      | Some _ -> failwith "Typed key miss matched a different key"
    done
  done;
  !misses
