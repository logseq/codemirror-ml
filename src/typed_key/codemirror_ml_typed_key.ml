module type S = sig
  type !'a t
  type packed

  val create : unit -> 'a t
  val uid : 'a t -> int
  val same : 'a t -> 'b t -> ('a, 'b) Type.eq option
  val pack : 'a t -> 'a -> packed
  val project : 'a t -> packed -> 'a option
end

(* Type.Id.uid does not distinguish fresh keys in Melange 7.0.1-55.
   Keep slot numbering separate from the typed witness. *)
let next_uid = Atomic.make 0

let rec fresh_uid () =
  let id = Atomic.get next_uid in
  if id = max_int then failwith "Typed key identity space exhausted";
  if Atomic.compare_and_set next_uid id (id + 1) then id else fresh_uid ()

module Make () : S = struct
  type 'a t = { identity : int ref; witness : 'a Type.Id.t }
  type packed = Pack : 'a t * 'a -> packed

  let create () = { identity = ref (fresh_uid ()); witness = Type.Id.make () }
  let uid key = !(key.identity)

  (* Independently bundled Melange runtimes can mint the same UID and tag.
     Only keys sharing the original reference may use the typed witness. *)
  let same left right =
    if left.identity == right.identity then
      Type.Id.provably_equal left.witness right.witness
    else None

  let pack key value = Pack (key, value)

  let project : type a. a t -> packed -> a option =
   fun key (Pack (stored_key, value)) ->
    match same key stored_key with
    | Some Type.Equal -> Some value
    | None -> None
end
