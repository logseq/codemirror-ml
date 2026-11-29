open Codemirror_perf

external performance_now : unit -> float = "now"
[@@mel.scope "performance"]

let gc_available : unit -> bool =
  [%mel.raw {|(function () { return typeof globalThis.gc === 'function'; })|}]

(* Pin the root through the collection even if V8 no longer needs the local. *)
let live_bytes root =
  let measure : 'a -> float =
    [%mel.raw
      {|(function (root) {
        const key = Symbol("codemirror-perf");
        globalThis[key] = root;
        try {
          globalThis.gc();
          globalThis.gc();
          return process.memoryUsage().heapUsed;
        } finally {
          delete globalThis[key];
        }
      })|}]
  in
  measure root

let () =
  (* Node includes its own executable path before the script name. *)
  let argv = Array.sub Sys.argv 1 (Array.length Sys.argv - 1) in
  Bench.main ~argv
    {
      backend = "melange-node";
      now = (fun () -> performance_now () /. 1000.);
      allocated_bytes = None;
      heap_probe = (if gc_available () then Some { live_bytes } else None);
    }
    Codemirror_perf_cases.all
