type cancel = unit -> unit

type t = {
  now_ms : unit -> float;
  request_frame : (float -> unit) -> cancel;
  set_timeout : delay_ms:float -> (unit -> unit) -> cancel;
}
