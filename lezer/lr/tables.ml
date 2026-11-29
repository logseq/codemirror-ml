(* Ported from @lezer/lr 1.4.13, parse.ts. See LICENSE. *)
open Constants

module Word16 = struct
  type t = bytes

  let of_encoded = Decode.u16

  let of_array values =
    let storage = Bytes.create (2 * Array.length values) in
    Array.iteri
      (fun i value -> Bytes.set_uint16_le storage (i lsl 1) value)
      values;
    storage

  let get table i = Bytes.get_uint16_le table (i lsl 1)
  let length table = Bytes.length table lsr 1
end

module Word32 = struct
  type t = bytes

  let of_encoded = Decode.u32

  let of_array values =
    let storage = Bytes.create (4 * Array.length values) in
    Array.iteri
      (fun i value -> Bytes.set_int32_le storage (i lsl 2) (Int32.of_int value))
      values;
    storage

  let length table = Bytes.length table lsr 2

  let get table i =
    let offset = i lsl 2 in
    let lo = Bytes.get_uint16_le table offset in
    let hi = Bytes.get_int16_le table (offset + 2) in
    lo lor (hi lsl 16)
end

type t = {
  states : Word32.t;
  data : Word16.t;
  goto : Word16.t;
  max_node : int;
  min_repeat_term : int;
  dynamic_precedences : (int, int) Hashtbl.t option;
}

let create ~states ~state_data ~goto ~max_node ~min_repeat_term
    ~dynamic_precedences =
  let state_words = Word32.length states in
  if state_words = 0 || state_words mod state_size <> 0 then
    invalid_arg "Invalid Lezer LR state table size";
  let dynamic_precedences =
    match dynamic_precedences with
    | [] -> None
    | pairs ->
        let map = Hashtbl.create (List.length pairs) in
        List.iter
          (fun (term, precedence) -> Hashtbl.replace map term precedence)
          pairs;
        Some map
  in
  {
    states;
    data = state_data;
    goto;
    max_node;
    min_repeat_term;
    dynamic_precedences;
  }

let max_node t = t.max_node
let min_repeat_term t = t.min_repeat_term

let dynamic_precedence t term =
  match t.dynamic_precedences with
  | None -> 0
  | Some map -> Option.value (Hashtbl.find_opt map term) ~default:0

let word = Word16.get
let state_data t = t.data
let data_at t i = word t.data i

let pair data i =
  let hi = word data (i + 1) in
  let hi = (hi lxor 0x8000) - 0x8000 in
  word data i lor (hi lsl 16)

let state_slot t state slot = Word32.get t.states ((state * state_size) + slot)
let state_flag t state flag = state_slot t state 0 land flag <> 0
let actions t state = state_slot t state 1
let skip t state = state_slot t state 2
let tokenizer_mask t state = state_slot t state 3
let default_reduce t state = state_slot t state 4
let forced_reduce t state = state_slot t state 5
let no_actions t state = data_at t (actions t state) = seq_end

let get_goto ?(loose = false) t state term =
  let table = t.goto in
  let rec find pos =
    let tag = word table pos in
    let last = tag land 1 <> 0 in
    let target = word table (pos + 1) in
    if last && loose then target
    else
      let start = pos + 2 in
      let stop = start + (tag lsr 1) in
      let rec find_state i =
        if i >= stop then if last then -1 else find stop
        else if word table i = state then target
        else find_state (i + 1)
      in
      find_state start
  in
  if term < 0 || term >= word table 0 then -1 else find (word table (term + 1))

let has_action t state term =
  let rec find in_actions i =
    let next = data_at t i in
    if next = seq_end then
      match data_at t (i + 1) with
      | kind when kind = seq_next -> find in_actions (pair t.data (i + 2))
      | kind when kind = seq_other -> pair t.data (i + 2)
      | _ when in_actions -> find false (skip t state)
      | _ -> 0
    else if next = term || next = err then pair t.data (i + 1)
    else find in_actions (i + 3)
  in
  find true (actions t state)

let all_actions t state visit =
  let rec scan i =
    if data_at t i = seq_end then
      if data_at t (i + 1) = seq_next then scan (pair t.data (i + 2)) else None
    else
      match visit (pair t.data (i + 1)) with
      | Some _ as result -> result
      | None -> scan (i + 3)
  in
  let default = default_reduce t state in
  if default = 0 then scan (actions t state)
  else
    match visit default with
    | Some _ as result -> result
    | None -> scan (actions t state)

let valid_action t state action =
  Option.is_some
    (all_actions t state (fun value -> if value = action then Some () else None))

let next_states t state =
  let rec scan i acc =
    let term = data_at t i in
    if term = seq_end then
      if data_at t (i + 1) = seq_next then scan (pair t.data (i + 2)) acc
      else List.rev acc
    else if data_at t (i + 2) land (reduce_flag lsr 16) = 0 then
      let target = data_at t (i + 1) in
      let acc =
        if List.exists (fun (_, seen) -> seen = target) acc then acc
        else (term, target) :: acc
      in
      scan (i + 3) acc
    else scan (i + 3) acc
  in
  scan (actions t state) []

let rec scan_token_actions t term acc add i =
  let next = data_at t i in
  if next = seq_end then
    match data_at t (i + 1) with
    | kind when kind = seq_next ->
        scan_token_actions t term acc add (pair t.data (i + 2))
    | kind when kind = seq_other -> add acc (pair t.data (i + 2)) true
    | _ -> ()
  else (
    if next = term then add acc (pair t.data (i + 1)) false;
    scan_token_actions t term acc add (i + 3))

let add_token_actions t state term acc ~add =
  scan_token_actions t term acc add (actions t state);
  scan_token_actions t term acc add (skip t state)
