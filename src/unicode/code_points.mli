(** Internal traversal and packing of Unicode code points and lone surrogates.
*)

val add : Buffer.t -> int -> unit
(** Packs a value in [0x0000..0x10FFFF] into the UTF-16 byte buffer. *)

val add_prefix : Buffer.t -> Utf16.t -> length:int -> unit
(** Copies the first [length] code units to the UTF-16 byte buffer. *)

val contents : Buffer.t -> Utf16.t
(** The buffer must contain packed UTF-16 code units. *)
