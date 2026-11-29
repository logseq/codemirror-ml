open Codemirror_ml_language.Language

(* The benchmark catalog is ASCII. Timings exercise the discovery policy;
   language integrations supply their own UTF-16 text operations. *)
module Ascii_text = struct
  type t = string

  let equal = String.equal
  let lowercase = String.lowercase_ascii
  let length = String.length
  let code_unit_at text index = Char.code text.[index]
  let sub = String.sub
  let last_index_of_code_unit text unit = String.rindex_opt text (Char.chr unit)

  let index_of text ~needle =
    let needle_length = length needle in
    let limit = length text - needle_length in
    let rec matches start offset =
      offset = needle_length
      || (text.[start + offset] = needle.[offset] && matches start (offset + 1))
    in
    let rec search start =
      if start > limit then None
      else if matches start 0 then Some start
      else search (start + 1)
    in
    search 0
end

module Immediate = struct
  type 'a t = 'a

  let return value = value
  let map f value = f value
end

module Discovery = Description.Make (Ascii_text) (Immediate)

let allocated_bytes () =
  match Sys.backend_type with
  | Native | Bytecode -> Gc.allocated_bytes ()
  | Other _ -> 0.

let measure ?max_bytes_per_op label operations run =
  let bytes = allocated_bytes () in
  let start = Sys.time () in
  let result = Sys.opaque_identity (run ()) in
  let seconds = Sys.time () -. start in
  let bytes = allocated_bytes () -. bytes in
  let operations = float_of_int operations in
  Printf.printf "%s  %.3fs  %.0f ops/s" label seconds (operations /. seconds);
  (match Sys.backend_type with
  | Native | Bytecode -> (
      let bytes_per_op = bytes /. operations in
      Printf.printf "  %.1f allocated B/op" bytes_per_op;
      match max_bytes_per_op with
      | Some limit when bytes_per_op > limit ->
          failwith
            (Printf.sprintf "%s exceeded %.0f allocated B/op" label limit)
      | _ -> ())
  | Other _ -> ());
  print_newline ();
  result

let repeat count operation =
  for index = 1 to count do
    ignore (Sys.opaque_identity (operation index))
  done

let () =
  let catalog =
    List.init 128 (fun index ->
        Discovery.create
          ~name:(Printf.sprintf "Language-%03d" index)
          ~aliases:[ Printf.sprintf "Mode-%03d" index ]
          (Ready index))
  in
  let mode = List.nth catalog 127 in
  let searches = 50_000 in
  (* Leave room for runtime variation while catching per-entry allocation. *)
  measure ~max_bytes_per_op:512. "Discover late exact alias in 128 languages"
    searches (fun () ->
      repeat searches (fun _ ->
          Discovery.match_language_name catalog "MODE-127"));
  ignore (Discovery.load mode);
  let loads = 2_000_000 in
  measure ~max_bytes_per_op:64. "Reuse successful load" loads (fun () ->
      repeat loads (fun _ -> Discovery.load mode));
  let keys = Array.init 40_000 (fun _ -> Data.key ()) in
  let build count =
    measure ~max_bytes_per_op:4096.
      (Printf.sprintf "Build %d-key contribution" count) count (fun () ->
        let result = ref Data.empty in
        for index = 0 to count - 1 do
          result := Data.set keys.(index) index !result
        done;
        !result)
  in
  ignore (build 10_000);
  let large = build 40_000 in
  let key = keys.(20_000) in
  let writes = 100_000 in
  measure ~max_bytes_per_op:4096. "Update one key in a 40000-key contribution"
    writes (fun () -> repeat writes (fun value -> Data.set key value large));
  let contributions = Data.combine ~base:large (List.init 7 (fun _ -> large)) in
  let reads = 200_000 in
  measure "Read one key across eight contributions" reads (fun () ->
      repeat reads (fun _ -> Data.get_all key contributions))
