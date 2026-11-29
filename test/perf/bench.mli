type observation = {
  checksum : int;
  counters : (string * int) list;
  sharing : Sharing.t option;
}

type 'state workload = {
  name : string;
  size : int;
  size_unit : string;
  prepare : iterations:int -> 'state;
  run : 'state -> iterations:int -> unit;
  observe : 'state -> observation;
}

type case = Case : 'state workload -> case

type heap_probe = { live_bytes : 'root. 'root -> float }
(** Force collection and return live managed-heap bytes while the supplied
    root is still strongly reachable. *)

type runtime = {
  backend : string;
  now : unit -> float;
  allocated_bytes : (unit -> float) option;
  heap_probe : heap_probe option;
}
(** [now] reads a monotonic clock in seconds. [allocated_bytes] reads a
    cumulative counter. Use [None] for unsupported capabilities. *)

val main : argv:string array -> runtime -> case list -> unit
(** Parse benchmark CLI options and write versioned JSON Lines to stdout.
    [argv] starts with the program name, followed by the options. Names, units,
    backend IDs and counter keys use ASCII letters, digits, underscore, dash,
    dot or slash. Case name and size pairs must be unique. *)
