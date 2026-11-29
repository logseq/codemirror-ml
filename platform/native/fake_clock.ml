module Ids = Map.Make (Int)

type 'a request = {
  mutable callback : 'a option;
  mutable unlink : (unit -> unit) option;
}

(* An indexed min-heap removes cancelled timers immediately without allocating
   a search path or retaining tombstones until their deadlines. *)
module Timers = struct
  type timer = {
    deadline : float;
    id : int;
    request : (unit -> unit) request;
    mutable index : int;
  }

  type t = { mutable items : timer array; mutable length : int }

  let empty =
    { deadline = infinity; id = 0; request = { callback = None; unlink = None };
      index = -1 }

  let create () = { items = [||]; length = 0 }

  let before a b = a.deadline < b.deadline || (a.deadline = b.deadline && a.id < b.id)

  let put t index timer =
    t.items.(index) <- timer;
    timer.index <- index

  let rec rise t index timer =
    let parent = (index - 1) / 2 in
    if index > 0 && before timer t.items.(parent) then (
      put t index t.items.(parent);
      rise t parent timer)
    else put t index timer

  let rec sink t index timer =
    let left = (2 * index) + 1 in
    if left >= t.length then put t index timer
    else
      let right = left + 1 in
      let child =
        if right < t.length && before t.items.(right) t.items.(left) then right else left
      in
      if before t.items.(child) timer then (
        put t index t.items.(child);
        sink t child timer)
      else put t index timer

  let resize t capacity =
    let items = Array.make capacity empty in
    Array.blit t.items 0 items 0 t.length;
    t.items <- items

  let add t timer =
    let index = t.length and capacity = Array.length t.items in
    if index = capacity then resize t (max 8 (2 * capacity));
    t.length <- index + 1;
    rise t index timer

  let remove t timer =
    let index = timer.index in
    let last = t.length - 1 in
    let replacement = t.items.(last) in
    timer.index <- -1;
    t.length <- last;
    t.items.(last) <- empty;
    if index < last then (
      let parent = (index - 1) / 2 in
      if index > 0 && before replacement t.items.(parent) then rise t index replacement
      else sink t index replacement);
    let capacity = Array.length t.items in
    if capacity > 8 && t.length <= capacity / 4 then resize t (capacity / 2)

  let first t = if t.length = 0 then empty else t.items.(0)
end

type t = {
  mutable now : float;
  mutable next : int;
  mutable frames : (float -> unit) request Ids.t;
  timers : Timers.t;
  mutable advancing : bool;
}

let create () =
  { now = 0.; next = 0; frames = Ids.empty; timers = Timers.create (); advancing = false }

let next_id t =
  let id = t.next in
  if id = max_int then failwith "Fake_host clock exhausted its callback IDs";
  t.next <- id + 1;
  id

let consume request run =
  match request.callback with
  | None -> ()
  | Some callback ->
      request.callback <- None;
      request.unlink <- None;
      run callback

let cancel request () =
  match request.unlink with
  | None -> ()
  | Some unlink -> consume request (fun _ -> unlink ())

let request_frame t callback =
  let id = next_id t in
  let unlink () = t.frames <- Ids.remove id t.frames in
  let request = { callback = Some callback; unlink = Some unlink } in
  t.frames <- Ids.add id request t.frames;
  cancel request

let set_timeout t ~delay_ms callback =
  let time = t.now +. delay_ms in
  if not (Float.is_finite time && delay_ms >= 0.) then
    invalid_arg "Fake_host clock requires a finite nonnegative delay";
  let request = { callback = Some callback; unlink = None } in
  let timer = { Timers.deadline = time; id = next_id t; request; index = -1 } in
  request.unlink <- Some (fun () -> Timers.remove t.timers timer);
  Timers.add t.timers timer;
  cancel request

let capability t =
  { Clock.now_ms = (fun () -> t.now); request_frame = request_frame t;
    set_timeout = set_timeout t }

let run_batch t run =
  if t.advancing then invalid_arg "Fake_host clock cannot be stepped recursively";
  t.advancing <- true;
  let failure = ref None in
  let protect callback =
    try callback () with exn ->
      let backtrace = Printexc.get_raw_backtrace () in
      if Option.is_none !failure then failure := Some (exn, backtrace)
  in
  Fun.protect (fun () -> run protect) ~finally:(fun () -> t.advancing <- false);
  match !failure with
  | None -> ()
  | Some (exn, backtrace) -> Printexc.raise_with_backtrace exn backtrace

let advance_to t time =
  if not (Float.is_finite time && time >= t.now) then
    invalid_arg "Fake_host clock cannot move backwards or to a nonfinite time";
  run_batch t (fun protect ->
      let rec loop () =
        let timer = Timers.first t.timers in
        if timer.deadline <= time then (
          Timers.remove t.timers timer;
          t.now <- timer.deadline;
          consume timer.request protect;
          loop ())
        else t.now <- time
      in
      loop ())

let run_frame t =
  run_batch t (fun protect ->
      let frames = t.frames in
      t.frames <- Ids.empty;
      Ids.iter
        (fun _ request -> consume request (fun callback -> protect (fun () -> callback t.now)))
        frames)
