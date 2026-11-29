open Codemirror_ml_state
open Codemirror_ml_search

let utf16 = Utf16.of_utf8
let selection = Editor_selection.single

let equal_text message actual expected =
  if not (Utf16.equal actual expected) then failwith message

let expect condition message = if not condition then failwith message

let create ?selection ?(extra = Extension.empty) doc =
  Editor_state.create ~doc ?selection
    ~extensions:(Extension.group [ Search_state.search (); extra ]) ()

let set_query state query =
  Editor_state.update state
    [ Transaction.spec ~effects:[ State_effect.of_ Search_state.set_search_query query ] () ]
  |> Transaction.state

let transaction command state =
  let result = ref None in
  let handled = command ~state ~dispatch:(fun transaction -> result := Some transaction) in
  expect (handled = Option.is_some !result) "unexpected dispatch";
  !result

let expect_main tr from to_ =
  let range = Editor_selection.main (Transaction.new_selection tr) in
  expect (Selection_range.from range = from && Selection_range.to_ range = to_)
    "incorrect selection in transaction"

let replace_next_maps_through_state_change () =
  let separator = utf16 "<br>" in
  let extra = Facet.of_ Editor_state.line_separator separator in
  let state = create ~selection:(selection ~head:1 0) ~extra
      (Change.Set.String (utf16 "a!a")) in
  let raw = Utf16.of_code_units [| 0xd800 |] in
  let replace = Utf16.concat [ raw; separator; utf16 "y" ] in
  let query = Search_state.query ~replace (utf16 "a") in
  let state = set_query state query in
  let tr = Option.get (transaction Search_state.replace_next state) in
  let changed = Transaction.state tr in
  expect_main tr 4 5;
  expect (Transaction.is_user_event tr "input.replace") "missing replace-next user event";
  expect (Transaction.scroll_into_view tr) "next match should request scrolling";
  expect (Text.lines (Editor_state.doc changed) = 2) "replacement separator was not structural";
  equal_text "incorrect replacement or surrogate payload"
    (Editor_state.slice_doc changed ()) (Utf16.concat [ replace; utf16 "!a" ])

let regexp_replacement_uses_real_captures () =
  let raw = Utf16.of_code_units [| 0xd800 |] in
  let source = Utf16.concat [ raw; utf16 "a!a" ] in
  let query =
    Search_state.query ~regexp:true ~replace:(utf16 "$1/$2")
      (utf16 "(?<unit>\\uD800)?(a)")
  in
  let state = set_query (create (Change.Set.String source)) query in
  let next = Result.get_ok (Search_state.get_cursor state query) in
  (match next () with
  | Some (Search_state.Regexp { named_captures = [ name, Some capture ]; _ }) ->
      equal_text "incorrect named capture key" (Search_text.to_utf16 name) (utf16 "unit");
      equal_text "incorrect named capture text" (Search_text.to_utf16 capture.text) raw;
      expect (capture.span = Some Search_text.{ from = 0; to_ = 1 }) "incorrect capture span"
  | _ -> failwith "missing named capture");
  let tr = Option.get (transaction Search_state.replace_all state) in
  expect (Transaction.is_user_event tr "input.replace.all") "missing replace-all user event";
  equal_text "incorrect regexp capture interpolation"
    (Editor_state.slice_doc (Transaction.state tr) ())
    (Utf16.concat [ raw; utf16 "/a!undefined/a" ])

let language_word_chars_and_read_only () =
  let language _ _ _ = [ [ Editor_state.Language_data.Value
        (Editor_state.Language_data.word_chars, utf16 "-") ] ] in
  let extra = Extension.group
      [ Facet.of_ Editor_state.language_data language;
        Facet.of_ Editor_state.read_only_facet true ] in
  let seen = ref [] in
  let query = Search_state.query ~whole_word:true
      ~test:(fun matched state span ->
        expect (Editor_state.read_only state) "query predicate context";
        equal_text "query predicate text" (Search_text.to_utf16 matched) (utf16 "foo");
        seen := span.Search_text.from :: !seen;
        true)
      (utf16 "foo") in
  let state = set_query (create ~extra (Change.Set.String (utf16 "foo-bar foo"))) query in
  expect (transaction Search_state.replace_next state = None) "read-only replace-next handled";
  expect (transaction Search_state.replace_all state = None) "read-only replace-all handled";
  expect (!seen = []) "read-only replacement called the predicate";
  let tr = Option.get (transaction Search_state.find_next state) in
  expect_main tr 8 11;
  expect (!seen = [ 8 ]) "custom word characters did not filter before the predicate"

let physical_lines_and_query_effects () =
  let extra = Facet.of_ Editor_state.line_separator (utf16 "||") in
  let state = create ~extra (Change.Set.String (utf16 "A\nB||C")) in
  let query = Search_state.query ~regexp:true (utf16 "[\\x0A]") in
  let other = Search_state.query (utf16 "missing") in
  let state =
    Transaction.state (Editor_state.update state
      [ Transaction.spec ~effects:[ State_effect.of_ Search_state.set_search_query other;
                                    State_effect.of_ Search_state.set_search_query query ] () ])
  in
  expect (Search_core.equal query (Search_state.get_search_query state)) "last query effect did not win";
  let next = Result.get_ok (Search_state.get_cursor state query) in
  (match next () with
  | Some (Search_state.Regexp { span = { from = 1; to_ = 2 }; _ }) -> ()
  | _ -> failwith "regexp by-line cursor missed the nonstructural LF");
  expect (next () = None) "regexp by-line cursor matched a structural break";
  let invalid = Search_state.query ~regexp:true (utf16 "(") in
  expect (Result.is_error (Search_state.get_cursor state invalid)) "invalid regexp compiled";
  let invalid_state = set_query state invalid in
  expect (transaction Search_state.find_next invalid_state = None) "invalid query dispatched"

let () =
  let cases =
    [ ("replace-next selection rebasing", replace_next_maps_through_state_change);
      ("regexp replacement capture mapping", regexp_replacement_uses_real_captures);
      ("language word characters and read-only", language_word_chars_and_read_only);
      ("physical line bounds and typed query effects", physical_lines_and_query_effects) ]
  in
  List.iter (fun (name, run) ->
    try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)) cases;
  Printf.printf "Search State: %d production integration cases passed\n%!" (List.length cases)
