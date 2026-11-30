(** Private backing storage and bounded memoization shared by UTF-16 and
    grapheme navigation. *)

type indicator_run = { first : int; last : int }

type backing =
  | Utf16 of string
  | Ascii of string

type t = {
  backing : backing;
  start : int;
  length : int;
  indicator_run : indicator_run option Atomic.t;
}

val view : string -> start:int -> length:int -> t
(** [start] is a code-unit offset in little-endian packed UTF-16 storage. *)

val view_ascii : string -> start:int -> length:int -> t
(** [start] is a byte/code-unit offset in ASCII storage. Every byte in the
    view must be below [0x80]; construction sites are responsible for this
    invariant. *)

val view_ascii_backing : backing -> start:int -> length:int -> t
(** Shares an already-created ASCII backing variant between views. *)

val unit_at : t -> int -> int

val point_at : t -> int -> int
(** The caller must ensure the index addresses a code unit inside the view. *)

val is_high : int -> bool
val is_low : int -> bool
