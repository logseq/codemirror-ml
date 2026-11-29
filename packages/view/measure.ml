(* Based on MeasureRequest and editorview.ts measurement scheduling, MIT. *)

module Key = Codemirror_ml_state.Typed_key

type key = unit Key.t

let key = Key.create

type ('view, 'value) request = {
  id : unit Key.t;
  key : key option;
  read : 'view -> 'value;
  write : ('value -> 'view -> unit) option;
}

let request ?key ?write read = { id = Key.create (); key; read; write }

type 'view packed = Request : ('view, 'value) request -> 'view packed
type 'view entry = { mutable request : 'view packed }

type 'view queue = {
  pending : 'view entry Queue.t;
  keys : (int, 'view entry) Hashtbl.t;
  ids : (int, unit) Hashtbl.t;
}

let create () =
  { pending = Queue.create (); keys = Hashtbl.create 8; ids = Hashtbl.create 8 }

let add q request =
  let id = Key.id request.id in
  if not (Hashtbl.mem q.ids id) then (
    Hashtbl.add q.ids id ();
    let packed = Request request in
    match request.key with
    | None -> Queue.add { request = packed } q.pending
    | Some key -> (
        let key = Key.id key in
        match Hashtbl.find_opt q.keys key with
        | Some entry ->
            let (Request prev) = entry.request in
            Hashtbl.remove q.ids (Key.id prev.id);
            entry.request <- packed
        | None ->
            let entry = { request = packed } in
            Hashtbl.add q.keys key entry;
            Queue.add entry q.pending))

let is_empty q = Queue.is_empty q.pending

let clear q =
  Queue.clear q.pending;
  Hashtbl.clear q.keys;
  Hashtbl.clear q.ids

type 'view measured =
  | Measured : ('value -> 'view -> unit) * 'value -> 'view measured

let read q ~report view =
  let batch = Queue.create () in
  Queue.transfer q.pending batch;
  Hashtbl.clear q.keys;
  Hashtbl.clear q.ids;
  let writes =
    Queue.fold
      (fun writes entry ->
        let (Request request) = entry.request in
        try
          let result = request.read view in
          match request.write with
          | Some write -> Measured (write, result) :: writes
          | None -> writes
        with exn ->
          report exn;
          writes)
      [] batch
    |> List.rev |> ref
  in
  fun () ->
    let ready = !writes in
    writes := [];
    List.iter
      (fun (Measured (write, value)) ->
        try write value view with exn -> report exn)
      ready
