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

type runtime = {
  backend : string;
  now : unit -> float;
  allocated_bytes : (unit -> float) option;
  heap_probe : heap_probe option;
}

type sample = { elapsed_seconds : float; allocated_bytes : float option }
type retention = { before_bytes : float; after_bytes : float }

let sample (runtime : runtime) case state ~iterations =
  let allocation_start = Option.map (fun read -> read ()) runtime.allocated_bytes in
  let start = runtime.now () in
  case.run state ~iterations;
  let elapsed_seconds = runtime.now () -. start in
  let allocated_bytes =
    match (allocation_start, runtime.allocated_bytes) with
    | Some before, Some read -> Some (read () -. before)
    | _ -> None
  in
  ignore (Sys.opaque_identity state);
  { elapsed_seconds; allocated_bytes }

let timed_samples runtime case ~iterations ~samples =
  let rec collect remaining acc =
    let state = case.prepare ~iterations in
    let result = sample runtime case state ~iterations in
    let acc = result :: acc in
    if remaining = 1 then (List.rev acc, case.observe state)
    else collect (remaining - 1) acc
  in
  collect samples []

let retained probe case ~iterations =
  let state = case.prepare ~iterations in
  let before_bytes = probe.live_bytes state in
  case.run state ~iterations;
  let after_bytes = probe.live_bytes state in
  { before_bytes; after_bytes }

let token label value =
  let allowed = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '-' | '.' | '/' -> true
    | _ -> false
  in
  if String.length value = 0 || not (String.for_all allowed value) then
    invalid_arg (label ^ " must be a nonempty benchmark identifier");
  "\"" ^ value ^ "\""

let number ~format value =
  if not (Float.is_finite value) || value < 0. then
    failwith "Benchmark runtime returned an invalid measurement";
  Printf.sprintf format value

let bytes = number ~format:"%.0f"
let nullable encode = function None -> "null" | Some value -> encode value
let json_array encode values =
  "[" ^ String.concat "," (List.map encode values) ^ "]"

let sample_json (sample : sample) =
  Printf.sprintf {|{"elapsed_seconds":%s,"allocated_bytes":%s}|}
    (number ~format:"%.17g" sample.elapsed_seconds)
    (nullable bytes sample.allocated_bytes)

let retention_json { before_bytes; after_bytes } =
  Printf.sprintf {|{"before_bytes":%s,"after_bytes":%s,"growth_bytes":%.0f}|}
    (bytes before_bytes) (bytes after_bytes) (after_bytes -. before_bytes)

let sharing_json (sharing : Sharing.t) =
  Printf.sprintf {|{"before_nodes":%d,"after_nodes":%d,"shared_nodes":%d}|}
    sharing.before_nodes sharing.after_nodes sharing.shared_nodes

let observation_json { checksum; counters; sharing } =
  let seen = Hashtbl.create (List.length counters) in
  let counter (key, value) =
    if Hashtbl.mem seen key then invalid_arg ("Duplicate counter name: " ^ key);
    Hashtbl.add seen key ();
    Printf.sprintf "%s:%d" (token "Counter name" key) value
  in
  Printf.sprintf {|{"checksum":%d,"counters":{%s},"sharing":%s}|} checksum
    (String.concat "," (List.map counter counters))
    (nullable sharing_json sharing)

let run_case ~iterations ~warmup ~samples ~retention (runtime : runtime)
    (Case case) =
  if warmup > 0 then (
    let state = case.prepare ~iterations:warmup in
    case.run state ~iterations:warmup;
    ignore (Sys.opaque_identity state));
  let timed, observation = timed_samples runtime case ~iterations ~samples in
  let memory =
    if retention then
      Option.map (fun probe -> retained probe case ~iterations) runtime.heap_probe
    else None
  in
  Printf.printf
    {|{"schema_version":1,"backend":%s,"case":%s,"size":%d,"size_unit":%s,"iterations":%d,"warmup_iterations":%d,"samples":%s,"retention":%s,"observation":%s}
%!|}
    (token "Backend" runtime.backend) (token "Case name" case.name) case.size
    (token "Size unit" case.size_unit) iterations warmup
    (json_array sample_json timed) (nullable retention_json memory)
    (observation_json observation)

let main ~argv runtime cases =
  let iterations = ref 1000 and warmup = ref 200 and samples = ref 7 in
  let name = ref None and size = ref None and retention = ref false in
  let options =
    [
      ( "--case",
        Arg.String (fun value -> name := Some value),
        "NAME Select a named case" );
      ( "--size",
        Arg.Int (fun value -> size := Some value),
        "N Select one input size" );
      ( "--iterations",
        Arg.Set_int iterations,
        "N Operations per sample (default 1000)" );
      ("--warmup", Arg.Set_int warmup, "N Warmup operations (default 200)");
      ( "--samples",
        Arg.Set_int samples,
        "N Timed samples per case and size (default 7)" );
      ( "--retention",
        Arg.Set retention,
        " Probe live heap in a separate post-GC pass" );
    ]
  in
  let fail message =
    prerr_endline message;
    exit 2
  in
  (try
     Arg.parse_argv ~current:(ref 0) argv options
       (fun arg -> raise (Arg.Bad ("Unexpected argument: " ^ arg)))
       "Usage: benchmark [options]"
   with
  | Arg.Bad message -> fail message
  | Arg.Help message ->
      print_string message;
      exit 0);
  if !iterations <= 0 || !samples <= 0 || !warmup < 0 then
    fail "Iterations and samples must be positive, and warmup must be nonnegative.";
  let seen = Hashtbl.create (List.length cases) in
  List.iter
    (fun (Case case) ->
      ignore (token "Case name" case.name);
      ignore (token "Size unit" case.size_unit);
      if case.size < 0 then invalid_arg "Benchmark size must be nonnegative";
      let key = (case.name, case.size) in
      if Hashtbl.mem seen key then
        invalid_arg ("Duplicate case and size: " ^ case.name);
      Hashtbl.add seen key ())
    cases;
  let matches requested value =
    Option.fold ~none:true ~some:(( = ) value) requested
  in
  let selected =
    List.filter
      (fun (Case case) -> matches !name case.name && matches !size case.size)
      cases
  in
  if selected = [] then fail "No benchmark matches the filters.";
  List.iter
    (run_case ~iterations:!iterations ~warmup:!warmup ~samples:!samples
       ~retention:!retention runtime)
    selected
