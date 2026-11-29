type t = { before_nodes : int; after_nodes : int; shared_nodes : int }

let measure ~key ~iter_nodes ~before ~after =
  let add nodes bucket node =
    let candidates = Option.value ~default:[] (Hashtbl.find_opt nodes bucket) in
    if List.exists (fun candidate -> candidate == node) candidates then false
    else (
      Hashtbl.replace nodes bucket (node :: candidates);
      true)
  in
  let before_table = Hashtbl.create 64 in
  let before_nodes = ref 0 in
  iter_nodes
    (fun node -> if add before_table (key node) node then incr before_nodes)
    before;
  let after_table = Hashtbl.create 64 in
  let after_nodes = ref 0 and shared_nodes = ref 0 in
  iter_nodes
    (fun node ->
      let bucket = key node in
      if add after_table bucket node then (
        incr after_nodes;
        match Hashtbl.find_opt before_table bucket with
        | Some candidates
          when List.exists (fun candidate -> candidate == node) candidates ->
            incr shared_nodes
        | _ -> ()))
    after;
  {
    before_nodes = !before_nodes;
    after_nodes = !after_nodes;
    shared_nodes = !shared_nodes;
  }
