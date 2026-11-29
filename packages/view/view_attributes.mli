(** Ordered editor and content attribute composition. *)

type t = (string * string) list

val combine : base:t -> t list -> t
(** Combine sources in order. Class and style values append, other later values
    replace earlier ones. Returns attributes in name order. *)
