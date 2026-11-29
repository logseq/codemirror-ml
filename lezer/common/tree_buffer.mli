(** A compact run of syntax nodes in preorder. Each record has four unsigned
    16-bit fields: node type ID, start, end, and the index after its subtree.
    Positions are relative to the start of the buffer and measured in UTF-16. *)

type t

val make : Node_set.t -> int array -> length:int -> t
(** Copy the records into storage owned by the buffer. The caller is responsible
    for valid preorder structure and type IDs in the node set. *)

val length : t -> int
val size : t -> int
val get : t -> int -> int
val node_set : t -> Node_set.t
val node_type : t -> int -> Node_type.t
val from : t -> int -> int
val to_ : t -> int -> int
val end_index : t -> int -> int

val slice : t -> start:int -> stop:int -> offset:int -> t
(** Rebase a range of whole records and their positions in a new buffer. *)

val shared_slice : t -> start:int -> stop:int -> offset:int -> t
(** Like [slice], with the same node identities as the source. *)

type identity

val identity : t -> identity
val identity_hash : identity -> int

val identity_index : t -> int -> int
(** A packed node's identity is the physical [identity] of its buffer and
    [identity_index] of its record. Persistent rewrites can share both. *)

val to_string : t -> string
val node_to_string : t -> int -> string
