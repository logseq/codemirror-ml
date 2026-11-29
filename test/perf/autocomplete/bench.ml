open Codemirror_ml_autocomplete

let ascii s = Array.init (String.length s) (fun i -> Char.code s.[i])

let measure ~allocated_bytes ~name ~iterations run =
  for _ = 1 to 3 do ignore (run ()) done;
  let bytes_before = allocated_bytes () in
  let started = Sys.time () in
  let checksum = ref 0 in
  for _ = 1 to iterations do
    checksum := !checksum + run ()
  done;
  let elapsed = Sys.time () -. started in
  let bytes_after = allocated_bytes () in
  Printf.printf "%s: %.0f ops/s" name (float_of_int iterations /. elapsed);
  (match bytes_before, bytes_after with
   | Some before, Some after ->
     Printf.printf ", %.0f allocated bytes/op" ((after -. before) /. float_of_int iterations)
   | _ -> ());
  Printf.printf ", checksum %d\n%!" !checksum

let ascii_case f =
  Array.map (fun unit -> if unit < 128 then Char.code (f (Char.chr unit)) else unit)

let ranking count =
  let unicode = Filter.{ lowercase = ascii_case Char.lowercase_ascii
                       ; uppercase = ascii_case Char.uppercase_ascii } in
  let options =
    List.init count (fun i -> Completion.make (ascii (Printf.sprintf "item%06d" (count - i))))
  in
  let input = State.{ source = (); result = Completion.result ~from:0 options; pattern = ascii "item" } in
  let compare_completions a b = compare (Completion.sort_label a) (Completion.sort_label b) in
  fun () ->
    List.length (State.rank ~unicode ~strict:false ~compare_completions [ input ])

let insertion () =
  let open Completion in
  let selections =
    List.init 256 (fun i ->
      let pos = 100 + (i * 39_000) in
      { anchor = pos; head = pos })
  in
  let main = List.hd selections in
  let payload = Array.make 1024 120 in
  let slices = ref 0 and copied_units = ref 0 in
  (* A virtual ten-million-unit document. Materialize the requested span. *)
  let slice ~from ~to_ =
    incr slices;
    Array.make (to_ - from) 97
  in
  let to_text input = copied_units := !copied_units + Array.length input; Array.copy input in
  let change_by_range apply =
    List.map (fun selection -> apply ~is_main:(selection == main) selection) selections
  in
  let plan () =
    insert_completion_text ~slice ~to_text ~change_by_range ~main payload
      ~from:(main.anchor - 16) ~to_:main.anchor
  in
  let sample = plan () in
  let first = Option.get (List.hd sample.changes).edit in
  if !slices <> 256 || !copied_units <> 1024 ||
     not (List.for_all (fun change -> (Option.get change.edit).insert == first.insert) sample.changes) then
    failwith "multi-cursor apply duplicated the main prefix or completion payload";
  Printf.printf "multi-cursor apply: %d prefix slices, %d copied payload units for 256 edits\n%!"
    !slices !copied_units;
  fun () -> List.length (plan ()).changes

let instantiate_snippet input =
  let input = ascii input in
  fun () ->
    let template = Snippet.parse input in
    let instance = Snippet.instantiate template ~at:0 ~line_text:[||] ~indent_unit:[||] in
    List.length instance.ranges

let snippet ~prefix ~linked count =
  let fields =
    List.init count (fun i ->
      if linked then "${1:x}" else Printf.sprintf "${%d:x}" (i + 1))
  in
  instantiate_snippet (String.concat "" (prefix :: fields))

let nested_snippet count =
  let opens = String.concat "" (List.init count (fun _ -> "${")) in
  instantiate_snippet (opens ^ "x" ^ String.make count '}')

let run ~allocated_bytes =
  measure ~allocated_bytes ~name:"rank 8,000 candidates" ~iterations:80 (ranking 8_000);
  measure ~allocated_bytes ~name:"apply across 256 cursors" ~iterations:3_000 (insertion ());
  measure ~allocated_bytes ~name:"parse 1,000 unique snippet fields" ~iterations:40
    (snippet ~prefix:"" ~linked:false 1_000);
  measure ~allocated_bytes ~name:"parse 8,000 unique snippet fields" ~iterations:20
    (snippet ~prefix:"" ~linked:false 8_000);
  measure ~allocated_bytes ~name:"parse 8,000 linked snippet fields" ~iterations:20
    (snippet ~prefix:"" ~linked:true 8_000);
  let unclosed count =
    snippet ~prefix:("${" ^ String.make count 'a') ~linked:true count
  in
  measure ~allocated_bytes ~name:"parse unclosed prefix with 4,000 inner fields" ~iterations:20
    (unclosed 4_000);
  measure ~allocated_bytes ~name:"parse unclosed prefix with 8,000 inner fields" ~iterations:20
    (unclosed 8_000);
  measure ~allocated_bytes ~name:"parse 1,000 nested fields with the same name" ~iterations:10
    (nested_snippet 1_000);
  measure ~allocated_bytes ~name:"parse 4,000 nested fields with the same name" ~iterations:10
    (nested_snippet 4_000)
