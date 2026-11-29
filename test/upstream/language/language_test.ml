open Codemirror_ml_language.Language

module Text = struct
  type t = int array

  let equal left right = left = right
  let length = Array.length
  let code_unit_at = Array.get
  let sub = Array.sub

  let lowercase =
    Array.map (function
      | unit when unit >= 0x41 && unit <= 0x5a -> unit + 0x20
      | 0x03a9 -> 0x03c9
      | unit -> unit)

  let index_of text ~needle =
    let rec search start =
      if start + length needle > length text then None
      else if equal (sub text start (length needle)) needle then Some start
      else search (start + 1)
    in
    search 0

  let last_index_of_code_unit text unit =
    let rec search index =
      if index < 0 then None
      else if code_unit_at text index = unit then Some index
      else search (index - 1)
    in
    search (length text - 1)
end

module Async = struct
  type 'a state = Waiting of ('a -> unit) list | Done of 'a
  type 'a t = 'a state ref

  let return value = ref (Done value)

  let pending () =
    let promise = ref (Waiting []) in
    let resolve value =
      match !promise with
      | Done _ -> failwith "Resolved twice"
      | Waiting observers ->
          promise := Done value;
          List.iter (fun observe -> observe value) (List.rev observers)
    in
    (promise, resolve)

  let map f promise =
    match !promise with
    | Done value -> return (f value)
    | Waiting observers ->
        let mapped, resolve = pending () in
        promise := Waiting ((fun value -> resolve (f value)) :: observers);
        mapped
end

module Description = Description.Make (Text) (Async)

let check condition label = if not condition then failwith label
let text value = Array.init (String.length value) (fun i -> Char.code value.[i])

let ready ?aliases ?extensions ?filename name =
  Description.create ~name:(text name) ?aliases ?extensions ?filename (Ready ())

let matched expected actual =
  match actual with
  | Some description -> expected == description
  | None -> false

let test_filename_discovery () =
  let matches literal value = Text.equal (text literal) value in
  let markdown = ready ~extensions:[ text "md"; text "md\n" ] "Markdown" in
  let named_file = ready ~filename:(matches "README.md") "Readme" in
  let later_pattern = ready ~filename:(matches "README.md") "Other Readme" in
  let later_extension = ready ~extensions:[ text "md" ] "Other Markdown" in
  let descriptions = [ markdown; named_file; later_pattern; later_extension ] in
  List.iter
    (fun (filename, expected) ->
      let actual = Description.match_filename descriptions (text filename) in
      check
        (match expected with
        | None -> Option.is_none actual
        | Some d -> matched d actual)
        filename)
    [
      ("README.md", Some named_file);
      ("doc.part.md", Some markdown);
      (".md", Some markdown);
      ("doc.md\n", Some markdown);
      ("doc.MD", None);
      ("doc.md.", None);
    ]

let test_name_discovery () =
  let short = ready ~aliases:[ text "JS" ] "JavaScript" in
  let exact = ready "Another js" in
  let omega = ready ~aliases:[ [| 0x03a9 |] ] "Omega" in
  let emoji = ready ~aliases:[ [| 0xd83d; 0xde00 |] ] "Emoji" in
  let descriptions = [ short; exact; omega; emoji ] in
  List.iter
    (fun (name, expected) ->
      let actual = Description.match_language_name descriptions name in
      check
        (match expected with
        | None -> Option.is_none actual
        | Some d -> matched d actual)
        "Unexpected language name match")
    [
      (text "ANOTHER JS", Some exact);
      (text "[jS]", Some short);
      (text "js]", None);
      (text "[js", None);
      (text "xjs [js]", None);
      (text "_js", None);
      (text "xJavaScripty", Some short);
      ([| 0x03c9 |], Some omega);
      ([| 0x00e9; 0x03a9; 0x21 |], Some omega);
      ([| 0x61; 0xd83d; 0xde00 |], None);
    ];
  check
    (Option.is_none
       (Description.match_language_name ~fuzzy:false descriptions (text "[js]")))
    "Fuzzy matching disabled"

let test_load_lifecycle () =
  let first, fail = Async.pending () in
  let second, succeed = Async.pending () in
  let attempts = ref [ first; second ] in
  let next () =
    match !attempts with
    | attempt :: rest ->
        attempts := rest;
        attempt
    | [] -> failwith "Unexpected extra load"
  in
  let description =
    Description.create ~name:(text "OCaml")
      (Load { load = next; support = Some "seed" })
  in
  check (Description.support description = Some "seed") "Seed support";
  let loading = Description.load description in
  check (loading == Description.load description) "Shared pending load";
  fail (Error "unavailable");
  check (!loading = Async.Done (Error "unavailable")) "Failure is delivered";
  check
    (Description.support description = Some "seed")
    "Failure preserves support";
  let retrying = Description.load description in
  check (retrying != loading) "Retry after asynchronous failure";
  succeed (Ok "loaded");
  check (!retrying = Async.Done (Ok "loaded")) "Success is delivered";
  check
    (Description.support description = Some "loaded")
    "Success stores support";
  check (retrying == Description.load description) "Cached successful load";
  Description.set_support description (Some "replacement");
  check
    (Description.support description = Some "replacement"
    && retrying == Description.load description)
    "Direct support updates preserve the cached operation";
  let sync_error =
    Description.create ~name:(text "Broken")
      (Load
         {
           load = (fun () -> Async.return (Error "unavailable"));
           support = None;
         })
  in
  check
    (Description.load sync_error != Description.load sync_error)
    "Retry after synchronous failure";
  let ready = ready "Ready" in
  check
    (Description.support ready = Some ()
    && !(Description.load ready) = Async.Done (Ok ()))
    "Already loaded support"

let test_data_order () =
  let open Data in
  let comment = key () in
  let unrelated_string_key = key () in
  let enabled = key () in
  let original = empty |> set comment "original" |> set enabled false in
  let first = set comment "//" original in
  let second = set unrelated_string_key "ignored" empty in
  let third = set comment ";" empty in
  let base = empty |> set enabled true |> set comment "#" in
  let contributions = combine ~base [ first; second; third ] in
  check (get comment original = Some "original") "Earlier contribution snapshot";
  check
    (get_all comment contributions = [ "//"; ";"; "#" ])
    "Contribution and base order";
  check (get_all enabled contributions = [ false; true ]) "Explicit false value";
  check
    (get_all unrelated_string_key contributions = [ "ignored" ])
    "Key identity"

let () =
  test_filename_discovery ();
  test_name_discovery ();
  test_load_lifecycle ();
  test_data_order ();
  print_endline "Language discovery, loading, and data tests passed"
