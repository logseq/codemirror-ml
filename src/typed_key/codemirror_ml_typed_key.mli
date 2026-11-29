(** Generative identities for typed, heterogeneous editor slots. *)

module type S = sig
  type !'a t
  (** A key within this family, indexed by its payload type. *)

  type packed
  (** A key and its payload with the index hidden. *)

  val create : unit -> 'a t
  (** Each call creates a fresh key, even at the same payload type. Raises
      [Failure] if the runtime-local UID space is exhausted. *)

  val uid : 'a t -> int
  (** Identity for indexing slots, unique across the six families in one library
      instance. Do not serialize it or compare it across library instances. Use
      {!same} to establish type equality after finding a candidate. *)

  val same : 'a t -> 'b t -> ('a, 'b) Type.eq option
  (** [Some Type.Equal] proves both arguments are the same key. Distinct keys at
      the same payload type also compare unequal. *)

  val pack : 'a t -> 'a -> packed
  (** Pair a key with a value of its payload type. *)

  val project : 'a t -> packed -> 'a option
  (** Recover the payload when the packed key is the requested key. *)
end

module Effect : S
module Annotation : S
module Facet : S
module Field : S
module Compartment : S
module Plugin : S
