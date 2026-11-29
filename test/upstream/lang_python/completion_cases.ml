(* Supplemental API case checked against @codemirror/lang-python 6.2.1
   at b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47. *)

open Codemirror_ml_autocomplete
open Codemirror_ml_state
open Codemirror_ml_lang_python

let utf16 text = Utf16.of_utf8 text |> Utf16.to_code_units
let utf8 text = Utf16.of_code_units text |> Utf16.to_utf8

let check condition message = if not condition then failwith message

let context state ~pos ~activation =
  {
    Completion.state;
    pos;
    activation;
    view = None;
    aborted = (fun () -> false);
    on_abort = (fun ~on_doc_change:_ _ -> ());
  }

let immediate = function
  | Completion.Immediate result -> result
  | Completion.Async _ -> failwith "Expected a synchronous Python completion"

let global_catalog_and_snippet () =
  let state =
    Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 "  pri")) ()
  in
  let application = ref None in
  let host =
    {
      Editor.apply_snippet =
        (fun template () option ~from ~to_ ->
          let instance =
            Snippet.instantiate template ~at:from ~line_text:(utf16 "  pri")
              ~indent_unit:(utf16 "  ")
          in
          application := Some (utf8 option.Completion.label, from, to_, instance));
    }
  in
  let result =
    match
      global_completion.run host (context state ~pos:5 ~activation:Implicit)
      |> immediate
    with
    | Some result -> result
    | None -> failwith "Expected globals for the typed word"
  in
  check (result.from = 2 && result.to_ = None) "Global query replacement range";
  check (List.length result.options = 163) "Global candidate count";
  let kind option = Option.map utf8 option.Completion.kind in
  let find label = List.find (fun option -> utf8 option.Completion.label = label) result.options in
  List.iter
    (fun (label, expected) -> check (kind (find label) = Some expected) label)
    [ ("True", "constant"); ("KeyError", "type"); ("range", "class"); ("print", "function") ];
  let snippets =
    List.filter_map
      (fun option ->
        Option.map (fun detail -> (utf8 option.Completion.label, utf8 detail))
          option.Completion.detail)
      result.options
  in
  check
    (snippets =
     [ ("def", "function"); ("for", "loop"); ("while", "loop");
       ("try", "/ except block"); ("if", "block"); ("if", "/ else block");
       ("class", "definition"); ("import", "statement"); ("from", "import") ])
    "Ordered Python keyword snippets";
  let option = find "def" in
  check (kind option = Some "keyword") "Snippet completion kind";
  (match option.apply with
  | Completion.Custom apply -> apply () option ~from:result.from ~to_:5
  | _ -> failwith "Expected executable snippet completion");
  match !application with
  | Some ("def", 2, 5, { Snippet.lines; ranges }) ->
      check (List.map utf8 lines = [ "def name(params):"; "    " ]) "Snippet text";
      check
        (ranges =
         [ { Snippet.field = 0; from = 6; to_ = 10 };
           { Snippet.field = 1; from = 11; to_ = 17 };
           { Snippet.field = 2; from = 24; to_ = 24 } ])
        "Snippet field positions"
  | _ -> failwith "Expected the snippet host to receive the replacement"

let supplemental_completion_cases =
  [ ("Python global catalog and snippet application", global_catalog_and_snippet) ]

let () =
  List.iter
    (fun (title, run) ->
      try run () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    supplemental_completion_cases;
  Printf.printf "Python completion: %d supplemental cases passed\n"
    (List.length supplemental_completion_cases)
