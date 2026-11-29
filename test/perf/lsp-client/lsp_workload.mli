val sizes : (int * int) list
val iterations : int

val setup : size:int -> files:int -> int -> int
(** Prepare a workspace with an already open document. The returned function
    runs that many one-character edits and returns the total patch text size. It
    checks that the client never serializes the full document during edits. *)
