type t
type input

val compile : int array -> string -> (t, string) result
(** Compile a pattern given as UTF-16 code units with prevalidated flags. *)

val prepare : int array -> input
(** Prepare a UTF-16 subject for reuse across searches. *)

val exec :
  t ->
  input ->
  int ->
  (((int * int) option array * (int array * (int * int) option) list option) option,
   string)
  result
(** Execute once with the given UTF-16 offset as JavaScript's [lastIndex].
    The first range is the whole match. An unmatched capture has no range.
    A zero-width match has an empty range. Named captures are listed in
    JavaScript property order and their names use UTF-16 code units. *)
