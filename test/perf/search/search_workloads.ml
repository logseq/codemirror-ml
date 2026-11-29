open Codemirror_ml_state
open Codemirror_ml_search

let catalog =
  [| ("bounded_string", [| (51_200, 800); (788_480, 800) |]);
     ("full_string", [| (51_200, 80); (788_480, 10) |]);
     ("bounded_regexp", [| (51_200, 800); (788_480, 800) |]) |]

let warmup_iterations iterations = min iterations 20

let prepare name size =
  let utf16 = Utf16.of_utf8 in
  let regexp = name = "bounded_regexp" in
  let doc, from, expected =
    if regexp then
      let line = utf16 (String.make 79 'a') in
      let doc = Text.of_lines (List.init (size / 80) (fun _ -> line) @ [ utf16 "needle" ]) in
      (doc, size, size)
    else
      let doc = Text.of_lines [ utf16 (String.make size 'a' ^ " needle") ] in
      let from = if name = "full_string" then 0 else size - 64 in
      (doc, from, size + 1)
  in
  let state = Editor_state.create ~doc:(Change.Set.Text doc) () in
  let spec = Search_state.query ~regexp (utf16 "needle") in
  fun () ->
    let next = Result.get_ok (Search_state.get_cursor ~from state spec) in
    match next () with
    | Some (String { span; _ } | Regexp { span; _ }) when span.from = expected -> ()
    | _ -> failwith "search benchmark did not find the expected occurrence"

let run prepared iterations =
  for _ = 1 to iterations do
    prepared ()
  done
