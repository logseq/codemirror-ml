(** Decoder for the v14 compact ASCII integer format. Malformed data raises
    [Invalid_argument]. *)

val u16 : string -> bytes

val u32 : string -> bytes
(** Decode directly into packed little-endian words. *)
