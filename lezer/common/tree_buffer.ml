(* Ported from Lezer Common 1.5.7, tree.ts. See LICENSE. *)
type identity = { hash : int }

type t = {
  data : bytes;
  length : int;
  set : Node_set.t;
  start : int;
  size : int;
  origin : int;
  identity : identity;
}

let next_identity = Atomic.make 0
let fresh_identity () = { hash = Atomic.fetch_and_add next_identity 1 }

let make set records ~length =
  let size = Array.length records in
  let data = Bytes.create (2 * size) in
  Array.iteri (fun i value -> Bytes.set_uint16_le data (2 * i) value) records;
  {
    data;
    length;
    set;
    start = 0;
    size;
    origin = 0;
    identity = fresh_identity ();
  }

let length t = t.length
let identity t = t.identity
let identity_hash identity = identity.hash
let identity_index t i = t.start + i
let size t = t.size
let node_set t = t.set
let word t i = Bytes.get_uint16_le t.data (2 * (t.start + i))
let node_type t i = Node_set.get t.set (word t i)
let from t i = (word t (i + 1) - t.origin) land 0xffff
let to_ t i = (word t (i + 2) - t.origin) land 0xffff
let end_index t i = (word t (i + 3) - t.start) land 0xffff

let get t i =
  if i < 0 || i >= t.size then invalid_arg "Tree_buffer.get";
  let value = word t i in
  match i land 3 with
  | 0 -> value
  | 3 -> (value - t.start) land 0xffff
  | _ -> (value - t.origin) land 0xffff

let slice_with_identity identity t ~start ~stop ~offset =
  if start < 0 || stop > t.size || stop < start || start lor stop land 3 <> 0
  then invalid_arg "Tree_buffer.slice";
  let rec extent i length =
    if i = stop then length
    else extent (i + 4) (max length ((to_ t i - offset) land 0xffff))
  in
  {
    t with
    length = extent start 0;
    start = t.start + start;
    size = stop - start;
    origin = t.origin + offset;
    identity;
  }

let slice t = slice_with_identity (fresh_identity ()) t
let shared_slice t = slice_with_identity t.identity t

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
