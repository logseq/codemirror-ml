(** Private backing storage and bounded memoization shared by UTF-16 and
    grapheme navigation. *)

type indicator_run = { first : int; last : int }

type t = {
  packed : string;
  start : int;
  length : int;
  indicator_run : indicator_run option Atomic.t;
}

val view : string -> start:int -> length:int -> t
val unit_at : t -> int -> int

val point_at : t -> int -> int
(** The caller must ensure the index addresses a code unit inside the view. *)

val is_high : int -> bool
val is_low : int -> bool
