open Codemirror_ml_autocomplete.Filter

(* All benchmark labels and patterns are ASCII. Corpus construction and matcher
   setup happen before timing, as each matcher is shared across many labels. *)
let units text = Array.init (String.length text) (fun i -> Char.code text.[i])

let map_ascii first last delta =
  Array.map (fun code -> if code >= first && code <= last then code + delta else code)

let unicode = { lowercase = map_ascii 65 90 32; uppercase = map_ascii 97 122 (-32) }

let candidates stems =
  Array.init 1024 (fun i ->
      let stem = stems.(i mod Array.length stems) in
      units (Printf.sprintf "%s%04d" stem i))

let rec sum_spans total = function
  | [] -> total
  | (from, to_) :: rest -> sum_spans (total + from + to_) rest

let exercise rounds matchers labels =
  let hits = ref 0 and checksum = ref 0 in
  for _ = 1 to rounds do
    for query = 0 to Array.length matchers - 1 do
      let matcher = matchers.(query) in
      for candidate = 0 to Array.length labels - 1 do
        match run matcher labels.(candidate) with
        | None -> ()
        | Some { score; spans } ->
          incr hits;
          checksum := sum_spans (!checksum + score) spans
      done
    done
  done;
  !hits, !checksum

let measure ~allocated_bytes name ~rounds matchers labels =
  let decisions = rounds * Array.length matchers * Array.length labels in
  ignore (exercise 8 matchers labels);
  let allocated_before = allocated_bytes () in
  let started = Sys.time () in
  let hits, checksum = exercise rounds matchers labels in
  let seconds = Sys.time () -. started in
  let total = float_of_int decisions in
  Printf.printf
    "%s: %d candidates, %d hits, checksum %d, %.0f candidates/s"
    name decisions hits checksum (total /. seconds);
  (match allocated_before, allocated_bytes () with
   | Some before, Some after ->
     Printf.printf ", %.2f allocated bytes/candidate" ((after -. before) /. total)
   | _ -> ());
  Printf.printf "\n%!"

let run ~allocated_bytes =
  let measure = measure ~allocated_bytes in
  let prefix = units "getElementBy" in
  let same_prefix = candidates [|"getElementById"; "getElementByClass"; "getElementByTag"|] in
  measure "strict same prefix" ~rounds:4096 [|strict ~unicode prefix|] same_prefix;
  measure "fuzzy same prefix" ~rounds:4096 [|fuzzy ~unicode prefix|] same_prefix;
  let mixed =
    candidates
      [|"getElementById"; "getElementsByClassName"; "GetElementByTagName";
        "get_editor_buffer"; "target_getElement"; "querySelector";
        "graphEditorBuffer"; "geoBlock"|]
  in
  let queries = [|"get"; "getE"; "getEl"; "gel"; "gEb"; "gEB"|] in
  let matchers = Array.map (fun query -> fuzzy ~unicode (units query)) queries in
  measure "fuzzy repeated shared queries" ~rounds:256 matchers mixed
