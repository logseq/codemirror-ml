(* Behavioral fixtures adapted from CodeMirror autocomplete 6.20.4 (MIT).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

open Codemirror_ml_autocomplete
open Completion
open State

let text value = Array.init (String.length value) (fun i -> Char.code value.[i])
let string value = String.init (Array.length value) (fun i -> Char.chr value.(i))
let text_case convert = Array.map (fun c -> if c < 128 then Char.code (convert (Char.chr c)) else c)

let unicode : Filter.unicode =
  { lowercase = text_case Char.lowercase_ascii; uppercase = text_case Char.uppercase_ascii }

let compare_completions a b = String.compare (string (sort_label a)) (string (sort_label b))
let item label = make (text label)
let items labels = List.map item (String.split_on_char ' ' labels)
let labels ranked = String.concat " " (List.map (fun entry -> string entry.completion.label) ranked)
let query pattern options = { source = (); result = result ~from:0 options; pattern = text pattern }

let rank inputs = rank ~unicode ~strict:false ~compare_completions inputs
let check_string expected actual =
  if expected <> actual then failwith (Printf.sprintf "expected %S, got %S" expected actual)

let check condition = if not condition then failwith "unexpected state"
let upstream_count = ref 0
let extra_count = ref 0

let run count name test =
  match test () with
  | () -> incr count
  | exception exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let upstream = run upstream_count
let extra = run extra_count

let rank_case name pattern options expected =
  upstream name (fun () -> check_string expected (labels (rank [ query pattern (items options) ])))

let word_options = "one onetwothree OneTwoThree two three"

let test_ranking () =
  rank_case "prefers by-word matches" "ott" word_options "OneTwoThree onetwothree";
  upstream "can merge multiple sources" (fun () ->
    check_string "one onet onetwothree OneTwoThree bonae"
      (labels (rank [ query "one" (items word_options); query "one" (items "onet bonae") ])));
  rank_case "only shows prefix matches for single-letter queries" "t" word_options "three two";
  rank_case "doesn't allow split matches for two-letter queries" "wr" word_options "";
  rank_case "prefers case-matched completions" "eTw" word_options "OneTwoThree onetwothree";
  rank_case "allows everything for empty patterns" "" "a b foo" "a b foo";
  rank_case "sorts alphabetically when score is equal" "a" "ac ab acc" "ab ac acc";
  upstream "sorts by sortText when given" (fun () ->
    let options = [ item "ab"; make ~sort_text:(text "aa") (text "ac") ] in
    check_string "ac ab" (labels (rank [ query "a" options ])));
  upstream "removes duplicate options" (fun () ->
    check_string "three two" (labels (rank [ query "t" (items "two"); query "t" (items "two three") ])));
  rank_case "handles all-uppercase words" "sel" "SCOPE_CATALOG SELECT SELECTIVE"
    "SELECT SELECTIVE SCOPE_CATALOG";
  rank_case "penalizes by-word matches with gaps" "abc" "xabc aVeryBigCar" "xabc aVeryBigCar";
  rank_case "prefers shorter options" "hair" "aVerySmallChair Hairstyle chair BigChair"
    "Hairstyle chair BigChair aVerySmallChair"

let slice doc ~from ~to_ =
  let from = max 0 (min from (Array.length doc)) in
  let to_ = max from (min to_ (Array.length doc)) in
  Array.sub doc from (to_ - from)

let line_start doc pos =
  let rec find i = if i <= 0 || doc.(i - 1) = 10 then i else find (i - 1) in
  find pos

let static options = complete_from_list ~slice ~line_start (items options)

let context state pos activation =
  { state; pos; activation; view = None; aborted = (fun () -> false)
  ; on_abort = (fun ~on_doc_change:_ _ -> ()) }

let ask source doc pos activation =
  match source (context doc pos activation) with
  | Immediate result -> result
  | Async _ -> failwith "expected an immediate source"

let word_source options ctx =
  let starter = static "a" in
  match ask starter ctx.state ctx.pos ctx.activation with
  | None -> Immediate None
  | Some source -> Immediate (Some { source with options = items options })

let tagged ~valid ctx =
  let seed = static "a" in
  let source = Option.get (ask seed ctx.state ctx.pos Explicit) in
  let valid_for = if valid then source.valid_for else None in
  Immediate
    (Some (result ?valid_for ~from:source.from [ item ("tag" ^ string_of_int ctx.pos) ]))

let once source =
  let called = ref false in
  fun ctx ->
    if !called then failwith "one-shot source requeried";
    called := true;
    source ctx

let replace doc (edit : edit) =
  Array.concat
    [ slice doc ~from:0 ~to_:edit.from
    ; edit.insert
    ; slice doc ~from:edit.to_ ~to_:(Array.length doc)
    ]

let change ~cursor_before ~cursor_after ~interaction old_doc (edit : edit) =
  let after_insert = edit.from + Array.length edit.insert in
  let map_pos assoc pos =
    if pos < edit.from then pos
    else if pos > edit.to_ then pos + after_insert - edit.to_
    else if edit.from = edit.to_ then (match assoc with After -> after_insert | Default_association -> pos)
    else if pos = edit.from then edit.from
    else if pos = edit.to_ then after_insert
    else match assoc with After -> after_insert | Default_association -> edit.from
  in
  { state_after = replace old_doc edit
  ; cursor_before
  ; cursor_after
  ; changes = edit
  ; doc_changed = true
  ; interaction
  ; slice
  ; map_pos
  ; touches = (fun ~from ~to_ -> from <= edit.to_ && to_ >= edit.from)
  }

let active_sources doc sources =
  List.filter_map
    (fun (source, active) ->
      match active with
      | Ready ready ->
        let from, to_ = active_range ready in
        Some { source; result = active_result ready; pattern = slice doc ~from ~to_ }
      | Pending _ | Inactive -> None)
    sources

type editor =
  { doc : text
  ; cursor : int
  ; sources : (int * (text, unit, unit, edit) source * (text, unit, unit, edit) active) list
  }

let editor initial sources =
  let doc = text initial in
  { doc; cursor = Array.length doc; sources = List.mapi (fun i source -> (i, source, Inactive)) sources }

let choices view =
  active_sources view.doc (List.map (fun (i, _, value) -> i, value) view.sources) |> rank

let settle view =
  let sources =
    List.map
      (fun (i, source, active) ->
        let active =
          match active with
          | Pending activation ->
            (match ask source view.doc view.cursor activation with
             | Some answer -> Ready (receive ~activation ~query_pos:view.cursor answer)
             | None -> Inactive)
          | Inactive | Ready _ -> active
        in
        (i, source, active))
      view.sources
  in
  let view = { view with sources } in
  let has_dialog = choices view <> [] in
  let active = clear_unmatched ~has_dialog (List.map (fun (_, _, active) -> active) sources) in
  { view with sources = List.map2 (fun (i, source, _) active -> (i, source, active)) sources active }

let start view =
  settle { view with sources = List.map (fun (i, source, _) -> (i, source, Pending Explicit)) view.sources }

let update view tr =
  let sources = List.map (fun (i, source, value) -> (i, source, update_active tr value)) view.sources in
  { doc = tr.state_after; cursor = tr.cursor_after; sources }

let type_before_publish value view =
  let insert = text value in
  let cursor_after = view.cursor + Array.length insert in
  let edit = { from = view.cursor; to_ = view.cursor; insert } in
  let tr = change ~cursor_before:view.cursor ~cursor_after ~interaction:(Typing { activate = true }) view.doc edit in
  update view tr

let delete_before_publish view =
  let cursor_after = view.cursor - 1 in
  let edit = { from = cursor_after; to_ = view.cursor; insert = [||] } in
  let tr = change ~cursor_before:view.cursor ~cursor_after ~interaction:Backspace view.doc edit in
  update view tr

let type_text value view = settle (type_before_publish value view)
let backspace view = settle (delete_before_publish view)

let expect expected view = check_string expected (labels (choices view)); view

let test_sources () =
  upstream "starts completion on input" (fun () ->
    editor "" [ word_source "one two" ] |> type_text "o" |> expect "one" |> ignore);
  upstream "further narrows completions on input" (fun () ->
    editor "" [ once (word_source "one okay ono") ]
    |> type_text "o" |> expect "okay one ono" |> type_text "n" |> expect "one ono"
    |> type_text "e" |> expect "one" |> type_text "k" |> expect "" |> ignore);
  upstream "doesn't abort on backspace" (fun () ->
    editor "" [ once (word_source "one okay"); once (word_source "ohai") ]
    |> type_text "on" |> expect "one" |> backspace |> expect "ohai okay one"
    |> backspace |> expect "" |> ignore);
  upstream "can backspace out entire word when explicit" (fun () ->
    editor "" [ word_source "one two" ] |> start |> expect "one two"
    |> type_text "o" |> expect "one" |> backspace |> expect "one two" |> ignore);
  upstream "stops explicit completion on non-spanning input" (fun () ->
    editor "" [ word_source "one two" ] |> start |> expect "one two"
    |> type_text "o" |> expect "one" |> type_before_publish " " |> expect ""
    |> delete_before_publish |> expect "" |> ignore);
  upstream "stops explicit completion when backspacing past start" (fun () ->
    editor "foo.o" [ word_source "one two" ] |> start |> expect "one"
    |> backspace |> expect "one two" |> backspace |> expect "" |> ignore);
  upstream "stops explicit completions for non-matching input" (fun () ->
    editor "" [ word_source "one" ] |> start |> expect "one"
    |> type_text "x" |> expect "" |> backspace |> expect "" |> ignore);
  upstream "calls sources again when necessary" (fun () ->
    editor "" [ tagged ~valid:true ] |> type_text "t" |> expect "tag1"
    |> type_text " t" |> expect "tag3" |> ignore);
  upstream "always calls span-less sources" (fun () ->
    editor "" [ tagged ~valid:false ] |> start |> expect "tag0"
    |> type_text "ta" |> expect "tag2" |> backspace |> expect "tag1"
    |> backspace |> expect "tag0" |> ignore);
  upstream "complete from list" (fun () ->
    editor "t" [ once (static "one two three") ] |> start |> expect "three two"
    |> type_text "h" |> expect "three" |> backspace |> expect "three two"
    |> backspace |> expect "one three two" |> ignore);
  upstream "complete from nonalphabetic list" (fun () ->
    editor "" [ static "$foo.bar $baz.boop $foo.quux" ] |> type_text "x" |> expect ""
    |> type_text "$" |> expect "$baz.boop $foo.bar $foo.quux" |> type_text "foo.b"
    |> expect "$foo.bar" |> ignore);
  upstream "supports unfitered completions" (fun () ->
    let unfiltered ctx = Immediate (Some (result ~from:ctx.pos ~filter:Unfiltered (items "ok hah"))) in
    editor "o" [ static "one two"; unfiltered ] |> start |> expect "ok hah one" |> ignore);
  upstream "can synchronously update results" (fun () ->
    let update_result (data : (_, _, _, _) source_result) ~from:_ ~to_:_ _ =
      Some (result ~from:data.from (List.filter (fun item -> Array.length item.label > 1) data.options))
    in
    let source _ = Immediate (Some (result ~update:update_result ~from:0 (items "a aha"))) in
    let view = editor "" [ once source ] |> type_text "a" |> expect "a aha" in
    let edit = { from = 1; to_ = 1; insert = text "h" } in
    change ~cursor_before:1 ~cursor_after:2 ~interaction:(Typing { activate = true }) view.doc edit
    |> update view |> expect "aha" |> ignore)

let apply_text doc ~main ~others ~from ~to_ value =
  let change_by_range f =
    f ~is_main:true main :: List.map (fun selection -> f ~is_main:false selection) others
  in
  let plan = insert_completion_text ~slice:(slice doc) ~to_text:Fun.id ~change_by_range ~main
      (text value) ~from ~to_ in
  let edits = List.filter_map (fun change -> change.edit) plan.changes in
  let edits = List.sort (fun (a : edit) b -> Int.compare b.from a.from) edits in
  let output = List.fold_left replace doc edits in
  check (plan.scroll_into_view && plan.user_event = "input.complete");
  (string output, plan.changes)

let cursor pos = { anchor = pos; head = pos }

let test_text_application () =
  upstream "replaces entire selected ranges" (fun () ->
    let result, _ = apply_text (text "hello world") ~main:{ anchor = 1; head = 5 }
        ~others:[] ~from:0 ~to_:1 "hey" in
    check_string "hey world" result);
  upstream "replaces inverted ranges" (fun () ->
    let result, _ = apply_text (text "hello world") ~main:{ anchor = 5; head = 1 }
        ~others:[] ~from:0 ~to_:1 "hey" in
    check_string "hey world" result);
  upstream "can cover range beyond cursor" (fun () ->
    let data = result ~from:0 ~to_:4 (items "brrrr") in
    let ready = receive ~activation:Explicit ~query_pos:2 data in
    let from, to_ = active_range ready in
    let output, _ = apply_text (text "brrr") ~main:(cursor 2) ~others:[] ~from ~to_ "brrrr" in
    check_string "brrrr" output);
  upstream "will complete for multiple cursors" (fun () ->
    let result, _ = apply_text (text "o\no") ~main:(cursor 1) ~others:[ cursor 3 ]
        ~from:0 ~to_:1 "okay" in
    check_string "okay\nokay" result);
  upstream "will not complete for multiple cursors if prefix doesn't match" (fun () ->
    let result, changes = apply_text (text "o\na") ~main:(cursor 1) ~others:[ cursor 3 ]
        ~from:0 ~to_:1 "okay" in
    check_string "okay\na" result;
    check (List.nth changes 1 = { edit = None; selection = cursor 3 }));
  upstream "preserves completion position when changes happen" (fun () ->
    let initial = editor "\n\n" [ word_source "pow" ] in
    let view = start { initial with cursor = 2 } in
    let edit = { from = 0; to_ = 0; insert = text "woooooo" } in
    let tr = change ~cursor_before:2 ~cursor_after:9 ~interaction:Other view.doc edit in
    let next = update view tr in
    match next.sources with
    | [ (_, _, Ready ready) ] ->
      let from, to_ = active_range ready in
      let result, _ = apply_text next.doc ~main:(cursor 9) ~others:[] ~from ~to_ "pow" in
      check_string "woooooo\n\npow" result
    | _ -> failwith "result lost after an unrelated change")

let test_core_edges () =
  extra "typing replay retains a slow result and reranks using the mapped span" (fun () ->
    let doc = text "o" in
    let data = Option.get (ask (once (word_source "one ok")) doc 1 Implicit) in
    let edit = { from = 1; to_ = 1; insert = text "n" } in
    let tr = change ~cursor_before:1 ~cursor_after:2 ~interaction:(Typing { activate = true }) doc edit in
    let replayed = update_active tr (Ready (receive ~activation:Implicit ~query_pos:1 data)) in
    check_string "one" (labels (rank (active_sources tr.state_after [ 0, replayed ]))));
  extra "backspace replay requests a new span-less result" (fun () ->
    let doc = text "ta" in
    let data = Option.get (ask (tagged ~valid:false) doc 2 Implicit) in
    let edit = { from = 1; to_ = 2; insert = [||] } in
    let tr = change ~cursor_before:2 ~cursor_after:1 ~interaction:Backspace doc edit in
    let replayed = update_active tr (Ready (receive ~activation:Implicit ~query_pos:2 data)) in
    check (replayed = Pending Implicit));
  extra "static sources maintain the 250-unit line boundary and explicit fallback" (fun () ->
    let word = text (String.make 260 'a') in
    let output = Option.get (ask (static "abc") word 260 Implicit) in
    check (output.from = 10);
    let doc = text "abc\n?" in
    check (ask (static "abc") doc 5 Implicit = None);
    check ((Option.get (ask (static "abc") doc 5 Explicit)).from = 5));
  extra "map invalidation and picked-completion reset" (fun () ->
    let data = result ~from:1 ~map:(fun _ _ -> None) (items "ab") in
    let doc = text "!a" in
    let current = Ready (receive ~activation:Explicit ~query_pos:2 data) in
    let edit = { from = 0; to_ = 0; insert = text "?" } in
    let tr = change ~cursor_before:2 ~cursor_after:3 ~interaction:Other doc edit in
    check (update_active tr current = Inactive);
    check (update_active { tr with interaction = Reset { activate = true } } current = Pending Implicit));
  extra "rank cache stays valid across unrelated edits" (fun () ->
    let data = result ~from:1 (items "ab") in
    let doc = text "!a?" in
    let before = Ready (receive ~activation:Explicit ~query_pos:2 data) in
    let edit = { from = 3; to_ = 3; insert = text "!" } in
    let tr = change ~cursor_before:2 ~cursor_after:2 ~interaction:Other doc edit in
    let after = update_active tr before in
    check (after == before);
    let previous = [ before ] and current = [ Pending Implicit; after ] in
    check (not (needs_rerank ~selection_set:false ~published:false ~touches:tr.touches ~previous ~current));
    check (needs_rerank ~selection_set:false ~published:true ~touches:tr.touches ~previous ~current);
    let touches ~from ~to_ = from = 1 && to_ = 2 in
    check (needs_rerank ~selection_set:false ~published:false ~touches ~previous ~current));
  extra "ranking preserves highlight callbacks, sections and boost" (fun () ->
    let section name rank = Section { name = text name; rank; header = None } in
    let options =
      [ make ~section:(section "A" Dynamic) (text "aa")
      ; make ~section:(section "B" Dynamic) ~boost:2. (text "ab")
      ; make ~section:(section "C" (Numeric 10.)) (text "ac")
      ; make ~display_label:(text "[ad]") (text "ad")
      ]
    in
    let get_match _ = function Some [ 0, 1 ] -> [ 1, 2 ] | _ -> failwith "bad original match" in
    let ranked = rank [ { (query "a" options) with result = result ~from:0 ~get_match options } ] in
    check_string "ad ac ab aa" (labels ranked);
    check ((List.hd ranked).highlights = [ 1, 2 ]));
  extra "stable score ties prefer source order and richer duplicates" (fun () ->
    let first = item "a" and identical = item "a" in
    let enriched = make ~kind:(text "variable") (text "a") in
    let next candidate source = { (query "a" [ candidate ]) with source } in
    let ranked = rank [ next first 1; next identical 2 ] in
    check (match ranked with [ entry ] -> entry.source = 1 && entry.completion == first | _ -> false);
    let ranked = rank [ next first 1; next identical 2; next enriched 3 ] in
    check (match ranked with [ entry ] -> entry.source = 3 && entry.completion == enriched | _ -> false));
  extra "apply passes the picked option and custom apply receives mapped endpoints" (fun () ->
    let candidate = make ~apply:(Insert_text [||]) (text "default") in
    let insert value ~from ~to_ ~picked =
      check_string "default" (string value);
      check (from = 2 && to_ = 5 && picked == candidate)
    in
    apply_to_range ~view:() ~insert candidate ~from:2 ~to_:5;
    let seen = ref None in
    let apply () _ ~from ~to_ = seen := Some (from, to_) in
    let custom = make ~apply:(Custom apply) (text "unused") in
    apply_to_range ~view:() ~insert custom ~from:4 ~to_:7;
    check (!seen = Some (4, 7)))

let test_editor_source () =
  extra "editor language data resolves a snippet source at a UTF-16 cursor" (fun () ->
    let module S = Codemirror_ml_state in
    let module Data = S.Editor_state.Language_data in
    let template = Snippet.parse (text "call(${value})") in
    let source =
      { Editor.run = fun host ->
          Editor.complete_from_list [ Editor.snippet_completion host template (item "call") ] }
    in
    let provider _ pos _ =
      if pos = 6 then [ [ Data.Value (Editor.language_data, source) ] ] else []
    in
    let state =
      S.Editor_state.create
        ~doc:(S.Change_set.String (S.Utf16.of_utf8 "🌿\n ca"))
        ~extensions:(S.Facet.of_ S.Editor_state.language_data provider) ()
    in
    let host =
      { Editor.apply_snippet = fun template insert picked ~from ~to_ ->
          let snippet = Snippet.instantiate template ~at:from ~line_text:[||] ~indent_unit:[||] in
          insert snippet.lines picked.label from to_ }
    in
    let configured = Editor.sources_at state ~pos:6 in
    let result = Option.get (ask ((List.hd configured).run host) state 6 Implicit) in
    let insert lines label from to_ =
      check (lines = [ text "call(value)" ] && label = text "call");
      check (from = 4 && to_ = 6)
    in
    let fallback _ ~from:_ ~to_:_ ~picked:_ = failwith "expected snippet application" in
    apply_to_range ~view:insert ~insert:fallback (List.hd result.options)
      ~from:result.from ~to_:6)

let run_tests () =
  test_ranking ();
  test_sources ();
  test_text_application ();
  test_core_edges ();
  test_editor_source ();
  Printf.printf "completion: %d upstream cases, %d extra cases\n" !upstream_count !extra_count
