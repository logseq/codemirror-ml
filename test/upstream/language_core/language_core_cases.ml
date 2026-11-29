open Codemirror_ml_language
module Text = Indent.Text

let text input = Result.get_ok (Text.of_utf8 input)
let check condition message = if not condition then failwith message

(* Isolated assertions from @codemirror/language test/test-syntax.ts,
   commit 21a38068286652eceb17d8e02da88cbed52f8263. *)
let tracks_indent_units () =
  let verify options tab_size width columns rendered =
    let indent = Result.get_ok (Indent.resolve_unit (List.map text options)) in
    check (Indent.get_indent_unit ~tab_size indent = width) "unit width";
    check
      (Text.equal (Indent.indent_string ~tab_size indent ~columns) (text rendered))
      "rendered indentation"
  in
  verify [] 4 2 4 "    ";
  verify [ "   " ] 4 3 4 "    ";
  verify [ "\t" ] 8 8 16 "\t\t";
  verify [ "\u{3000}" ] 4 1 2 "\u{3000}\u{3000}";
  verify [ "\t\t"; "ignored" ] 4 8 10 "\t\t  "

let rejects_bad_indent_units () =
  List.iter
    (fun literal ->
      let candidate = text literal in
      match Indent.resolve_unit [ candidate; text "  " ] with
      | Error (Indent.Invalid_indent_unit input) ->
          check (Text.equal input candidate) "error carries the first invalid unit"
      | Ok _ -> failwith "invalid indent unit was accepted")
    [ ""; "\t "; "hello" ]

let () =
  let cases =
    [
      ("tracks indent units (isolated)", tracks_indent_units);
      ("errors for bad indent units (isolated)", rejects_bad_indent_units);
    ]
  in
  List.iter
    (fun (name, run) ->
      try run () with Failure message -> failwith (name ^ ": " ^ message))
    cases;
  Printf.printf "Language core: %d cases passed\n" (List.length cases)
