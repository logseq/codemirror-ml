open Codemirror_ml_autocomplete
module State = Codemirror_ml_state
module S = State.Editor_state
module T = State.Transaction
module Range = State.Selection_range
module Selection = State.Editor_selection
module View = Codemirror_ml_view
module V = View.Editor_view
module K = View.Keymap
module Events = View.View_event

let check condition message = if not condition then failwith message
let text = State.Utf16.of_utf8
let units input = State.Utf16.to_code_units (text input)
let string units = State.Utf16.to_utf8 (State.Utf16.of_code_units units)
let insert input = State.Change_set.String (text input)
let dispatch view tr = check (Result.is_ok (V.dispatch view tr)) "dispatch"

let specs view specs =
  check (Result.is_ok (V.dispatch_specs view specs)) "dispatch specs"

let doc view = S.slice_doc (V.state view) () |> State.Utf16.to_utf8

let ranges view =
  S.selection (V.state view)
  |> Selection.ranges
  |> List.map (fun range -> (Range.anchor range, Range.head range))

let keypress view =
  let context = K.create_context () and editor = K.create_editor_id () in
  fun ?(shift = false) key ->
    let state () = V.state view in
    let map = Result.get_ok (K.state_map ~platform:K.Linux (state ())) in
    let event : K.event =
      {
        key = K.key_of_name key;
        modifiers = { K.no_modifiers with shift };
        base_key = None;
        shifted_key = None;
        is_modifier = false;
      }
    in
    let pressed =
      K.dispatch_state map context ~now_ms:0. ~editor event ~state
        ~dispatch_transaction:(dispatch view)
    in
    pressed.handled && pressed.prevent_default

let language_data key value =
  State.Facet.of_ S.language_data (fun _ _ _ ->
      [ [ S.Language_data.Value (key, value) ] ])

(* Editor-backed variant of the upstream final-stop case. Exercise lazy
   installation, which is outside the pure template reducer's contract. *)
let snippet_navigation () =
  let picked = State.Annotation.define () and last_tr = ref None in
  let host =
    {
      View.View_host.inert with
      hit_test =
        (fun ~precise:_ point -> Some { pos = int_of_float point.x; assoc = 0 });
    }
  in
  let view =
    V.create ~host
      ~extensions:(State.Facet.of_ S.allow_multiple_selections true)
      ~dispatch_transactions:(fun transactions view ->
        last_tr := List.nth_opt transactions 0;
        V.update view transactions)
      ()
  in
  let completion =
    Snippet.snippet_completion ~picked_completion:picked
      (units "${1:one}+${1:one} ${2} ${0}")
      (Completion.make (units "pair"))
  in
  let apply () =
    match completion.apply with
    | Completion.Custom apply -> apply view completion ~from:0 ~to_:0
    | _ -> failwith "custom snippet completion"
  in
  apply ();
  let tr = Option.get !last_tr in
  check
    (Option.fold ~none:false ~some:(( == ) completion) (T.annotation tr picked)
    && T.is_user_event tr "input.complete"
    && T.scroll_into_view tr)
    "snippet annotates the transaction and scrolls";
  check
    (doc view = "one+one  " && ranges view = [ (0, 3); (4, 7) ])
    "first transaction installs and selects linked occurrences";
  let marker_count = ref 0 and mark_count = ref 0 in
  S.facet (V.state view) V.decorations
  |> List.iter (function
    | V.Dynamic _ -> ()
    | V.Static decorations ->
        State.Range_set.between (View.Decoration.indexed_ranges decorations)
          ~from:0 ~to_:9 (fun _ _ value ->
            let decoration = State.Range_value.payload value in
            (match View.Decoration.widget_of decoration with
            | Some widget
              when Option.fold ~none:false
                     ~some:(List.mem ("class", "cm-snippetFieldPosition"))
                     (View.Decoration.Widget.attributes widget) ->
                incr marker_count
            | _
              when List.mem
                     ("class", "cm-snippetField")
                     (View.Decoration.attributes decoration) ->
                incr mark_count
            | _ -> ());
            true));
  check
    (!marker_count = 2 && !mark_count = 2)
    "field marks and empty-field widgets";
  specs view [ S.replace_selection (V.state view) (insert "𐐷") ];
  check
    (doc view = "𐐷+𐐷  " && ranges view = [ (2, 2); (5, 5) ])
    "linked edits and selection mapping count UTF-16 units";
  let press = keypress view in
  check (press "Tab" && ranges view = [ (6, 6) ]) "Tab advances";
  check
    (press ~shift:true "Tab" && ranges view = [ (0, 2); (3, 5) ])
    "Shift-Tab returns";
  check
    (V.handle_event view
       (Events.create Events.pointer_down { x = 6.; y = 0.; button = 0 })
    && ranges view = [ (6, 6) ])
    "pointer dispatch moves to the hit field";
  check
    (press "Tab" && ranges view = [ (7, 7) ] && not (press "Tab"))
    "final stop clears the snippet";
  specs view [ T.spec ~selection:(Selection.single 0) () ];
  apply ();
  check
    (press "Escape"
    && Option.is_none (Snippet.active_snippet (V.state view))
    && not (press "Escape"))
    "Escape clears a reactivated snippet"

let word_windows () =
  let state =
    S.create
      ~extensions:(language_data S.Language_data.word_chars (text "-🤖"))
      ~doc:
        (insert
           ("café café α2 snake-case b🤖\n" ^ String.make 49_961 ' '
          ^ "inside boundaryOutside after\n" ^ String.make 260 'z'))
      ()
  in
  let query activation pos =
    let context : (_, unit) Completion.context =
      {
        state;
        pos;
        activation;
        view = None;
        aborted = (fun () -> false);
        on_abort = (fun ~on_doc_change:_ _ -> ());
      }
    in
    match Word.complete_any_word context with
    | Completion.Immediate result -> result
    | Completion.Async _ -> failwith "word completion is synchronous"
  in
  let result = Option.get (query Completion.Implicit 4) in
  let labels =
    List.map (fun option -> string option.Completion.label) result.options
  in
  check
    (result.from = 0 && labels = [ "café"; "α2"; "snake-case"; "b🤖"; "inside" ])
    "word ordering, current-occurrence exclusion and bounded whole words";
  let valid = Option.get result.valid_for in
  check
    (valid (units "b🤖") ~from:0 ~to_:3 state
    && not (valid (units "a b") ~from:0 ~to_:3 state))
    "full-range word validation";
  check
    (Option.is_none (query Completion.Implicit 10))
    "implicit activation requires a token";
  let end_pos = State.Text.length (S.doc state) in
  let last = Option.get (query Completion.Implicit end_pos) in
  check (last.from = end_pos - 250) "token suffix window after scan window";
  let many =
    List.init 2_200 (fun index -> Printf.sprintf "word%04d" index)
    |> String.concat " "
  in
  let state = S.create ~doc:(insert many) () in
  match
    Word.complete_any_word
      {
        state;
        pos = String.length many;
        activation = Completion.Explicit;
        view = None;
        aborted = (fun () -> false);
        on_abort = (fun ~on_doc_change:_ _ -> ());
      }
  with
  | Completion.Immediate (Some result) ->
      check (List.length result.options = 2_000) "option cap"
  | _ -> failwith "explicit word collection"

let quote_language source_tree =
  let module L = Codemirror_ml_language.Language in
  let module P = Lezer_common in
  let data = L.define_language_facet () in
  let top = P.Node_type.define ~top:true ~name:"Doc" 0 in
  let quote = P.Node_type.define ~name:"String" 1 in
  let parser =
    P.Parser.create (fun input _ _ ->
        let length = P.Input.length input in
        let children =
          match source_tree length with
          | None -> [||]
          | Some (from, to_) ->
              [|
                (from, P.Tree.Node (P.Tree.make quote [||] ~length:(to_ - from)));
              |]
        in
        P.Partial_parse.create
          ~advance:(fun () ->
            P.Partial_parse.Done (P.Tree.make top children ~length))
          ~parsed_pos:(fun () -> length)
          ~stop_at:ignore)
  in
  L.extension (L.create data parser)

let bracket_transactions () =
  let extensions =
    State.Extension.group
      [
        Closebrackets.close_brackets ();
        language_data Closebrackets.language_data
          {
            brackets = Some (List.map text [ "("; "«"; "'"; "'''" ]);
            before = Some (text "!");
            string_prefixes = Some [ text "r" ];
          };
        State.Facet.of_ K.keymap Closebrackets.close_brackets_keymap;
        quote_language (function 3 -> Some (0, 3) | _ -> None);
      ]
  in
  let view = V.create ~doc:(insert "!") ~extensions () in
  let type_ input =
    V.handle_event view (Events.create Events.before_input (text input))
  in
  let marked pos = Closebrackets.closed_bracket_at (V.state view) pos in
  check (not (type_ "((")) "input ignores multiple Unicode characters";
  V.set_composing view true;
  check
    ((not (type_ "(")) && doc view = "!")
    "composition bypasses pair insertion";
  V.set_composing view false;
  check
    (type_ "(" && doc view = "()!" && ranges view = [ (1, 1) ] && marked 1)
    "configured punctuation allows pair insertion";
  specs view [ S.replace_selection (V.state view) (insert "𐐷") ];
  check
    (marked 3 && not (marked 1))
    "tracked closing position follows a UTF-16 edit";
  check
    (type_ ")" && doc view = "(𐐷)!" && ranges view = [ (4, 4) ] && marked 3)
    "typing the tracked closer moves past it with the upstream replacement \
     mapping";
  specs view [ T.spec ~selection:(Selection.single 4) () ];
  check
    (type_ "«"
    && doc view = "(𐐷)«»!"
    && keypress view "Backspace"
    && doc view = "(𐐷)!")
    "configured matching pair is atomically deleted";
  specs view
    [
      T.spec
        ~changes:
          (State.Change_set.Edit
             { from = 5; to_ = None; insert = Some (insert "\n") })
        ~selection:(Selection.single 6) ();
    ];
  check (not (marked 3)) "markers on another line are discarded";
  let quoted =
    V.create ~doc:(insert "r''") ~selection:(Selection.single 3) ~extensions ()
  in
  let type_quote () =
    V.handle_event quoted (Events.create Events.before_input (text "'"))
  in
  check
    (type_quote () && doc quoted = "r''''''" && ranges quoted = [ (4, 4) ])
    "a prefixed string node enables triple quote insertion";
  check
    (type_quote () && doc quoted = "r''''''" && ranges quoted = [ (7, 7) ])
    "typing inside generated triple quotes skips all closing quotes"

let () =
  snippet_navigation ();
  word_windows ();
  bracket_transactions ();
  print_endline "3 autocomplete editor integration cases passed"
