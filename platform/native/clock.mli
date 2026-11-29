(** Native counterparts of animation frames, timers, and the clock read by the
    pinned CodeMirror View. A cancellation can be called repeatedly. *)

type cancel = unit -> unit
(** Releases the pending callback. Calls after delivery have no effect. *)

type t = {
  now_ms : unit -> float;
  (** Monotonic time in milliseconds. *)
  request_frame : (float -> unit) -> cancel;
  (** Schedule for the next frame, passing that frame's monotonic timestamp.
      Requests made by a frame callback await a later frame. *)
  set_timeout : delay_ms:float -> (unit -> unit) -> cancel;
  (** Schedule after a finite nonnegative delay. A zero delay is deferred. *)
}
