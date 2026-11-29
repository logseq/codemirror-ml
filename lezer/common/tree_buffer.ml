(* Ported from Lezer Common 1.5.7, tree.ts. See LICENSE. *)
type t = { data : bytes; length : int; set : Node_set.t; identity_hash : int }

let next_identity = Atomic.make 0
let create data length set =
  { data; length; set; identity_hash = Atomic.fetch_and_add next_identity 1 }

let make set records ~length =
  let data = Bytes.create (2 * Array.length records) in
  Array.iteri (fun i value -> Bytes.set_uint16_le data (2 * i) value) records;
  create data length set

let length t = t.length
let identity_hash t = t.identity_hash
let size t = Bytes.length t.data / 2
let node_set t = t.set
let get t i = Bytes.get_uint16_le t.data (2 * i)
let node_type t i = Node_set.get t.set (get t i)
let from t i = get t (i + 1)
let to_ t i = get t (i + 2)
let end_index t i = get t (i + 3)

let slice t ~start ~stop ~offset =
  let data = Bytes.create (2 * (stop - start)) in
  let rec copy i length =
    if i = stop then create data length t.set
    else
      let j = 2 * (i - start) in
      let finish = (to_ t i - offset) land 0xffff in
      Bytes.set_uint16_le data j (get t i);
      Bytes.set_uint16_le data (j + 2) (from t i - offset);
      Bytes.set_uint16_le data (j + 4) finish;
      Bytes.set_uint16_le data (j + 6) (end_index t i - start);
      copy (i + 4) (max length finish)
  in
  copy start 0

let rec write_node out t i =
  Buffer.add_string out (Node_name.display (node_type t i));
  let stop = end_index t i in
  if i + 4 < stop then (
    Buffer.add_char out '(';
    write_siblings out t (i + 4) stop;
    Buffer.add_char out ')')

and write_siblings out t i stop =
  if i < stop then (
    write_node out t i;
    let next = end_index t i in
    if next < stop then Buffer.add_char out ',';
    write_siblings out t next stop)

let node_to_string t i =
  let out = Buffer.create 32 in
  write_node out t i;
  Buffer.contents out

let to_string t =
  let out = Buffer.create 32 in
  write_siblings out t 0 (size t);
  Buffer.contents out
