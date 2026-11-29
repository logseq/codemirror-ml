module Lezer = Codemirror_ml_lezer_highlight.Highlight
module T = Lezer.Tags
module Style = Codemirror_ml_language.Highlight.Highlight_style
module One_dark = Codemirror_ml_theme_one_dark.One_dark

let run ~now_ms ?allocated_bytes () =
  let one_dark = Style.style One_dark.one_dark_highlight_style in
  let multiply_modified =
    (* Matching a tag must not enumerate these 2^32 possible subsets. *)
    List.init 32 (fun _ -> Lezer.Tag.define_modifier ())
    |> List.fold_left (fun tag apply -> apply tag) T.variable_name
  in
  let inputs =
    [|
      [ T.control_keyword ];
      [ T.definition (T.function_ T.variable_name) ];
      [ T.integer ];
      [ T.heading2; T.link; T.emphasis ];
      [ T.doc_comment ];
      [ T.brace ];
      [ multiply_modified ];
    |]
  in
  let iterations = 1_000_000 in
  let match_tokens repeats =
    let matches = ref 0 in
    for _ = 1 to repeats do
      Array.iter
        (fun tags -> matches := !matches + List.length (one_dark tags))
        inputs
    done;
    !matches
  in
  ignore (match_tokens 10_000);
  let initial_bytes =
    Option.map (fun allocated -> allocated ()) allocated_bytes
  in
  let started = now_ms () in
  let matches = match_tokens iterations in
  let elapsed_ms = now_ms () -. started in
  let tokens = iterations * Array.length inputs in
  if matches <> iterations * 8 then
    failwith "Unexpected highlight benchmark result";
  Printf.printf "%d tokens in %.1f ms, %.0f tokens/s\n" tokens elapsed_ms
    (float_of_int tokens *. 1000. /. elapsed_ms);
  match (initial_bytes, allocated_bytes) with
  | Some initial, Some allocated ->
      Printf.printf "%.1f allocated bytes/token (OCaml GC counter)\n"
        ((allocated () -. initial) /. float_of_int tokens)
  | _ -> ()
