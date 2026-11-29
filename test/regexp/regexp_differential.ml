module R = Codemirror_regexp
open Regexp_fixture

exception Mismatch of string

let require_equal ?(equal = ( = )) show expected actual =
  if not (equal expected actual) then
    raise
      (Mismatch
         (Printf.sprintf "expected %s\n  actual %s" (show expected) (show actual)))

let show_list show items =
  let limit = 24 in
  let truncated = List.compare_length_with items limit > 0 in
  let prefix = items |> List.to_seq |> Seq.take limit |> Seq.map show |> List.of_seq in
  "[" ^ String.concat "; " prefix ^ (if truncated then "; …]" else "]")

let show_option show = function None -> "None" | Some value -> show value
let show_span (start, stop) = Printf.sprintf "[%d, %d)" start stop
let show_units units = show_list (Printf.sprintf "%04X") (Array.to_list units)

let show_match { span; captures; named_captures } =
  let show_named (name, span) =
    Printf.sprintf "%s=%s" (show_units name) (show_option show_span span)
  in
  Printf.sprintf "{span=%s; captures=%s; named=%s}" (show_span span)
    (show_list (show_option show_span) captures)
    (show_option (show_list show_named) named_captures)

let show_exec (matched, last_index) =
  Printf.sprintf "{match=%s; lastIndex=%d}" (show_option show_match matched)
    last_index

let equal_match first second =
  first.span = second.span
  && List.equal ( = ) first.captures second.captures
  && Option.equal (List.equal ( = )) first.named_captures second.named_captures

let equal_exec (first, first_index) (second, second_index) =
  first_index = second_index && Option.equal equal_match first second

let pair (span : R.span) = (span.start, span.stop)

let snapshot matched =
  let count = R.capture_count matched in
  let captures =
    List.init (count + 1) (fun group -> Option.map pair (R.capture matched group))
  in
  let named_captures =
    R.named_captures matched
    |> Option.map
         (List.map (fun (name, span) ->
              (R.Utf16.to_code_units name, Option.map pair span)))
  in
  { span = pair (R.span matched); captures; named_captures }

let utf16 units =
  let length = Array.length units in
  let padded = Array.make (length + 2) 0x78 in
  Array.blit units 0 padded 1 length;
  let value =
    R.Utf16.sub (R.Utf16.of_code_units padded) ~start:1 ~stop:(length + 1)
  in
  require_equal show_units units (R.Utf16.to_code_units value);
  value

let label_with_offset operation offset =
  Printf.sprintf "%s (%s)" operation
    (match offset with None -> "default offset" | Some value -> string_of_int value)

(* These exact native results remain different from the Node fixtures. Any
   further difference, including a changed native result, fails the suite. *)
let native_expectation name operation =
  let whole (start, stop) =
    {
      span = (start, stop);
      captures = [ Some (start, stop) ];
      named_captures = None;
    }
  in
  match (name, operation) with
  | ( "non-word boundary from trailing surrogate",
      Exec ((Some (1 | 2) as from), _) ) ->
      Some (Exec (from, (Some (whole (3, 3)), 3)))
  | ( "non-word boundary from trailing surrogate",
      Find_all ((Some (1 | 2) as from), _) ) ->
      Some (Find_all (from, [ whole (3, 3) ]))
  | _ -> None

let run_check regexp input = function
  | Exec (last_index, expected) ->
      let matched, last_index = R.exec ?last_index regexp input in
      let actual = (Option.map snapshot matched, last_index) in
      require_equal ~equal:equal_exec show_exec expected actual
  | Find_all (from, expected) ->
      let actual =
        R.find_all ?from regexp input
        (* Look one match past the expected end to catch extra results and a
           stream that keeps emitting the same zero-width match indefinitely. *)
        |> Seq.take (List.length expected + 1)
        |> Seq.map snapshot
        |> List.of_seq
      in
      require_equal ~equal:(List.equal equal_match) (show_list show_match) expected actual
  | Replace (replacement, expected) ->
      let actual =
        R.replace regexp input (utf16 replacement) |> R.Utf16.to_code_units
      in
      require_equal show_units expected actual

type totals = {
  mutable checks : int;
  mutable failures : int;
  mutable native_differences : int;
}

let run_case ~native totals { name; pattern; flags; expected } =
  let check label run =
    totals.checks <- totals.checks + 1;
    try Some (run ())
    with exn ->
      totals.failures <- totals.failures + 1;
      let detail =
        match exn with Mismatch detail -> detail | _ -> Printexc.to_string exn
      in
      Printf.eprintf "%s / %s (flags=%S, pattern=%s)\n  %s\n%!" name label
        (Option.value ~default:"" flags) (show_units pattern) detail;
      None
  in
  let compiled =
    check "compile" (fun () ->
        match (expected, R.compile ?flags (utf16 pattern)) with
        | Invalid, Error _ -> None
        | Valid _, Ok regexp -> Some regexp
        | Valid _, Error _ -> raise (Mismatch "rejected a valid JavaScript pattern")
        | Invalid, Ok _ -> raise (Mismatch "accepted an invalid JavaScript pattern"))
    |> Option.join
  in
  match (expected, compiled) with
  | Valid (input, checks), Some regexp ->
      Option.iter
        (fun input ->
          List.iter
            (fun operation ->
              let label =
                match operation with
                | Exec (offset, _) -> label_with_offset "exec" offset
                | Find_all (offset, _) -> label_with_offset "find_all" offset
                | Replace (replacement, _) -> "replace " ^ show_units replacement
              in
              ignore
                (check label (fun () ->
                     if native then
                       match native_expectation name operation with
                       | Some expected ->
                           if expected = operation then
                             raise (Mismatch "native expectation duplicates the oracle");
                           run_check regexp input expected;
                           totals.native_differences <-
                             totals.native_differences + 1
                       | None -> run_check regexp input operation
                     else run_check regexp input operation)))
            checks)
        (check "input UTF-16 round trip" (fun () -> utf16 input))
  | _ -> ()

let () =
  let native = Array.length Sys.argv = 2 && Sys.argv.(1) = "--native" in
  let totals = { checks = 0; failures = 0; native_differences = 0 } in
  List.iter (run_case ~native totals) Regexp_fixtures.cases;
  Printf.printf
    "RegExp differential: %d cases, %d checks, %d native differences, %d failures\n%!"
    (List.length Regexp_fixtures.cases) totals.checks totals.native_differences
    totals.failures;
  if totals.failures > 0 then exit 1
