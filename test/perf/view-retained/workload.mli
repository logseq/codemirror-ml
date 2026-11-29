val updates : int

val prepare : string -> unit -> int
(** Prepare the shared decorated two-window workload for ["incremental"] or
    ["full"]. The returned closure runs the timed updates and reports the number
    of top-level tiles physically retained by the final update. *)
