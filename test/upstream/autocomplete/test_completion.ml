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

module Editor_cases = struct
  module Editor = Codemirror_ml_state
  module Host = Codemirror_ml_view
  module View = Codemirror_ml_autocomplete.View
  open Editor

  module Timers = Map.Make (struct
    type t = float * int

    let compare = compare
  end)

  type clock = {
    mutable now : float;
    mutable sequence : int;
    mutable timers : (unit -> unit) Timers.t;
    deferred : (unit -> unit) Queue.t;
  }

  let clock () =
    {
      now = 0.;
      sequence = 0;
      timers = Timers.empty;
      deferred = Queue.create ();
    }

  let timeout clock ~delay_ms callback =
    let key = (clock.now +. delay_ms, clock.sequence) in
    clock.sequence <- clock.sequence + 1;
    clock.timers <- Timers.add key callback clock.timers;
    fun () -> clock.timers <- Timers.remove key clock.timers

  let rec drain clock =
    match Queue.take_opt clock.deferred with
    | None -> ()
    | Some callback ->
        callback ();
        drain clock

  let advance clock delay =
    let until = clock.now +. delay in
    let rec loop () =
      drain clock;
      match Timers.min_binding_opt clock.timers with
      | Some (((time, _) as key), callback) when time <= until ->
          clock.now <- time;
          clock.timers <- Timers.remove key clock.timers;
          callback ();
          loop ()
      | _ -> clock.now <- until
    in
    loop ()

  let timeout_of context =
    let view = Option.get context.view in
    Host.Editor_view.set_timeout view

  let slow producer delay context =
    Async
      (fun respond ->
        let (_ : unit -> unit) =
          timeout_of context ~delay_ms:delay (fun () ->
              match producer context with
              | Immediate result -> respond (Ok result)
              | Async start -> start respond)
        in
        ())

  let pattern = Result.get_ok (compile_match_before (text {|\w+$|}))
  let word_valid = Result.get_ok (compile_valid_for (text {|^\w*|}))

  let from labels context =
    let word = match_before pattern context in
    let from = match word with None -> context.pos | Some word -> word.from in
    Immediate
      (if Option.is_some word || context.activation = Explicit then
         Some (result ~from ~valid_for:word_valid (items labels))
       else None)

  let tagged valid context =
    let from =
      match match_before pattern context with
      | None -> context.pos
      | Some word -> word.from
    in
    let valid_for = if valid then Some word_valid else None in
    Immediate
      (Some
         (result ?valid_for ~from [ item ("tag" ^ string_of_int context.pos) ]))

  type scenario = { line : int; title : string; run : unit -> unit }

  let with_view ?(doc = "") ?selection ?(extra = Codemirror_ml_state.Extension.empty) sources run =
    let clock = clock () in
    let content = ref [] and exceptions = ref [] in
    let host =
      {
        Host.View_host.inert with
        now_ms = (fun () -> clock.now);
        set_timeout = timeout clock;
        defer = (fun callback -> Queue.add callback clock.deferred);
        set_attributes = (fun ~editor:_ ~content:attrs -> content := attrs);
      }
    in
    let source_selection =
      Option.value selection
        ~default:(Editor_selection.single (String.length doc))
    in
    let config =
      Codemirror_ml_autocomplete.Config.make ~override:sources
        ~interaction_delay:0. ~update_sync_time:40.
        ~activate_on_typing_delay:10. ()
    in
    let extensions =
      Extension.group
        [
          View.autocompletion ~config ();
          extra;
          Facet.of_ Editor_state.allow_multiple_selections true;
        ]
    in
    let view =
      Host.Editor_view.create ~host
        ~doc:(Change_set.String (Utf16.of_utf8 doc))
        ~selection:source_selection ~extensions
        ~report_exception:(fun context exn ->
          exceptions := (context, exn) :: !exceptions)
        ()
    in
    Fun.protect
      ~finally:(fun () -> check (Host.Editor_view.destroy view = Ok ()))
      (fun () ->
        run view clock content;
        match !exceptions with
        | [] -> ()
        | (context, exn) :: _ ->
            failwith (context ^ ": " ^ Printexc.to_string exn))

  let scenario line title ?doc ?selection sources run =
    {
      line;
      title;
      run = (fun () -> with_view ?doc ?selection (sources ()) run);
    }

  let state = Host.Editor_view.state

  let expect doc view =
    check_string doc (Utf16.to_utf8 (Editor_state.slice_doc (state view) ()))

  let options value view =
    let labels =
      List.map
        (fun option -> string option.label)
        (View.current_completions (state view))
    in
    check_string value (String.concat " " labels)

  let dispatch view spec =
    check (Host.Editor_view.dispatch_specs view [ spec ] = Ok ())

  let change view ?to_ ?insert from =
    dispatch view
      (Transaction.spec
         ~changes:
           (Change_set.Edit
              {
                from;
                to_;
                insert =
                  Option.map
                    (fun insert -> Change_set.String (Utf16.of_utf8 insert))
                    insert;
              })
         ())

  let head view =
    Selection_range.head
      (Editor_selection.main (Editor_state.selection (state view)))

  let type_ view text =
    let pos = head view in
    let text = Utf16.of_utf8 text in
    let changes =
      Change_set.Edit
        { from = pos; to_ = None; insert = Some (Change_set.String text) }
    in
    dispatch view
      (Transaction.spec ~changes ~user_event:"input.type"
         ~selection:(Editor_selection.single (pos + Utf16.length text))
         ())

  let del view =
    let pos = head view in
    let changes =
      Change_set.Edit { from = pos - 1; to_ = Some pos; insert = None }
    in
    dispatch view (Transaction.spec ~changes ~user_event:"delete.backward" ())

  let start view = check (View.start_completion view)
  let accept view = check (View.accept_completion view)

  let ranking line title doc sources expected =
    scenario line title ~doc sources (fun view clock _ ->
        start view;
        advance clock 50.;
        options expected view)

  let words labels () = [ source (from labels) ]
  let once_words labels () = [ source (once (from labels)) ]
  let static labels = complete_from_editor_list (items labels)

  let scenarios =
    [
      ranking 138 "prefers by-word matches" "ott" (words word_options)
        "OneTwoThree onetwothree";
      ranking 140 "can merge multiple sources" "one"
        (fun () -> [ source (from word_options); source (from "onet bonae") ])
        "one onet onetwothree OneTwoThree bonae";
      ranking 142 "only shows prefix matches for single-letter queries" "t"
        (words word_options) "three two";
      ranking 144 "doesn't allow split matches for two-letter queries" "wr"
        (words word_options) "";
      ranking 146 "prefers case-matched completions" "eTw" (words word_options)
        "OneTwoThree onetwothree";
      ranking 148 "allows everything for empty patterns" "" (words "a b foo")
        "a b foo";
      ranking 150 "sorts alphabetically when score is equal" "a"
        (words "ac ab acc") "ab ac acc";
      ranking 152 "sorts by sortText when given" "a"
        (fun () ->
          [
            source (fun _ ->
                Immediate
                  (Some
                     (result ~from:0 ~to_:1
                        [ item "ab"; make ~sort_text:(text "aa") (text "ac") ])));
          ])
        "ac ab";
      ranking 155 "removes duplicate options" "t"
        (fun () -> [ source (from "two"); source (from "two three") ])
        "three two";
      ranking 157 "handles all-uppercase words" "sel"
        (words "SCOPE_CATALOG SELECT SELECTIVE")
        "SELECT SELECTIVE SCOPE_CATALOG";
      ranking 159 "penalizes by-word matches with gaps" "abc"
        (words "xabc aVeryBigCar") "xabc aVeryBigCar";
      ranking 161 "prefers shorter options" "hair"
        (fun () -> [ static "aVerySmallChair Hairstyle chair BigChair" ])
        "Hairstyle chair BigChair aVerySmallChair";
      scenario 165 "will eagerly populate the result list when a source is slow"
        ~doc:"on"
        (fun () -> [ source (from "one two"); source (slow (from "ono") 100.) ])
        (fun view clock _ ->
          start view;
          advance clock 90.;
          options "one" view;
          check (View.completion_status (state view) = Some `Pending);
          advance clock 60.;
          options "one ono" view);
      scenario 174 "starts completion on input" (words "one two")
        (fun view clock _ ->
          type_ view "o";
          advance clock 10.;
          options "one" view);
      scenario 179 "further narrows completions on input"
        (once_words "one okay ono") (fun view clock _ ->
          type_ view "o";
          advance clock 10.;
          options "okay one ono" view;
          type_ view "n";
          options "one ono" view;
          type_ view "e";
          options "one" view;
          type_ view "k";
          options "" view);
      scenario 190 "doesn't abort on backspace"
        (fun () ->
          [ source (once (from "one okay")); source (once (from "ohai")) ])
        (fun view clock _ ->
          type_ view "on";
          advance clock 10.;
          options "one" view;
          del view;
          options "ohai okay one" view;
          del view;
          options "" view);
      scenario 199 "can backspace out entire word when explicit"
        (words "one two") (fun view clock _ ->
          start view;
          advance clock 50.;
          options "one two" view;
          type_ view "o";
          options "one" view;
          del view;
          options "one two" view);
      scenario 208 "stops explicit completion on non-spanning input"
        (words "one two") (fun view clock _ ->
          start view;
          advance clock 50.;
          options "one two" view;
          type_ view "o";
          options "one" view;
          type_ view " ";
          options "" view;
          del view;
          options "" view);
      scenario 219 "stops explicit completion when backspacing past start"
        ~doc:"foo.o" (words "one two") (fun view clock _ ->
          start view;
          advance clock 50.;
          options "one" view;
          del view;
          options "one two" view;
          del view;
          options "" view);
      scenario 231 "stops explicit completions for non-matching input"
        (words "one") (fun view clock _ ->
          start view;
          advance clock 50.;
          options "one" view;
          type_ view "x";
          options "" view;
          del view;
          options "" view);
      scenario 240 "resets selection after refinement"
        (once_words "primitive-classnames print proxy")
        (fun view clock content ->
          type_ view "p";
          advance clock 10.;
          options "primitive-classnames print proxy" view;
          type_ view "rin";
          options "print primitive-classnames" view;
          let selected = Option.get (View.selected_completion (state view)) in
          let active =
            Option.get (Codemirror_ml_autocomplete.State.dialog (state view))
          in
          check_string "print" (string selected.label);
          check
            (List.assoc_opt "aria-activedescendant" !content
            = Some (active.id ^ "-0")));
      scenario 250 "calls sources again when necessary"
        (fun () -> [ source (tagged true) ])
        (fun view clock _ ->
          type_ view "t";
          advance clock 10.;
          options "tag1" view;
          type_ view " t";
          advance clock 10.;
          options "tag3" view);
      scenario 257 "always calls span-less sources"
        (fun () -> [ source (tagged false) ])
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "tag0" view;
          type_ view "ta";
          advance clock 10.;
          options "tag2" view;
          del view;
          advance clock 10.;
          options "tag1" view;
          del view;
          advance clock 10.;
          options "tag0" view);
      scenario 268 "adjust completions when changes happen during query"
        (fun () -> [ source (slow (once (from "one ok")) 100.) ])
        (fun view clock _ ->
          type_ view "o";
          advance clock 80.;
          type_ view "n";
          advance clock 30.;
          options "one" view);
      scenario 277 "doesn't cancel completions when deleting before they finish"
        (fun () -> [ source (slow (tagged false) 80.) ])
        (fun view clock _ ->
          type_ view "ta";
          advance clock 80.;
          del view;
          advance clock 90.;
          options "tag1" view);
      scenario 286 "preserves the dialog on irrelevant changes" ~doc:"woo o"
        (words "one two") (fun view clock _ ->
          start view;
          advance clock 50.;
          options "one" view;
          let dialog view =
            Option.get (Codemirror_ml_autocomplete.State.dialog (state view))
          in
          let before = dialog view in
          change view ~insert:"!" 0;
          let after = dialog view in
          check
            (before.id = after.id
            && before.options == after.options
            && before.opened_at = after.opened_at
            && before.anchor + 1 = after.anchor));
      scenario 298 "replaces entire selected ranges" ~doc:"hello world"
        ~selection:(Editor_selection.single ~head:5 1) (words "one hey")
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "hey" view;
          accept view;
          expect "hey world" view);
      scenario 309 "replaces inverted ranges" ~doc:"hello world"
        ~selection:(Editor_selection.single ~head:1 5) (words "one hey")
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "hey" view;
          accept view;
          expect "hey world" view);
      scenario 320 "can cover range beyond cursor" ~doc:"brrr"
        (fun () ->
          [
            source (fun _ ->
                Immediate (Some (result ~from:0 ~to_:4 [ item "brrrr" ])));
          ])
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "brrrr" view;
          accept view;
          expect "brrrr" view);
      scenario 330 "complete from list" ~doc:"t"
        (fun () -> [ source (once (run_source (static "one two three"))) ])
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "three two" view;
          type_ view "h";
          options "three" view;
          del view;
          options "three two" view;
          del view;
          options "one three two" view);
      scenario 341 "complete from nonalphabetic list"
        (fun () -> [ static "$foo.bar $baz.boop $foo.quux" ])
        (fun view clock _ ->
          type_ view "x";
          advance clock 10.;
          check (View.completion_status (state view) = None);
          type_ view "$";
          advance clock 10.;
          options "$baz.boop $foo.bar $foo.quux" view;
          type_ view "foo.b";
          options "$foo.bar" view);
      {
        line = 353;
        title = "calls abort handlers";
        run =
          (fun () ->
            let events = ref [] in
            let record value = events := value :: !events in
            let producer context =
              record ("start " ^ string_of_bool (context.aborted ()));
              context.on_abort ~on_doc_change:false (fun () -> record "aborted");
              slow
                (fun context ->
                  record ("fin " ^ string_of_bool (context.aborted ()));
                  from "one two" context)
                50. context
            in
            with_view ~doc:"one two\nthree four "
              [ source producer ]
              (fun view clock _ ->
                start view;
                advance clock 80.;
                dispatch view
                  (Transaction.spec ~selection:(Editor_selection.single 1) ());
                advance clock 80.;
                check_string "start false, aborted, fin true"
                  (String.concat ", " (List.rev !events))));
      };
      scenario 370 "supports unfitered completions" ~doc:"o"
        (fun () ->
          [
            static "one two";
            source (fun context ->
                Immediate
                  (Some
                     (result ~from:context.pos ~filter:Unfiltered
                        (items "ok hah"))));
          ])
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "ok hah one" view);
      scenario 378 "will complete for multiple cursors" ~doc:"o\no"
        ~selection:
          (Editor_selection.create
             [ Selection_range.cursor 1; Selection_range.cursor 3 ])
        (words "okay")
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "okay" view;
          advance clock 80.;
          accept view;
          expect "okay\nokay" view);
      scenario 390
        "will not complete for multiple cursors if prefix doesn't match"
        ~doc:"o\na"
        ~selection:
          (Editor_selection.create
             [ Selection_range.cursor 1; Selection_range.cursor 3 ])
        (words "okay allo")
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "okay" view;
          accept view;
          expect "okay\na" view);
      scenario 401 "can synchronously update results"
        (fun () ->
          let update (prior : editor_result) ~from:_ ~to_:_ (_ : editor_context)
              =
            Some
              (result ~from:prior.from
                 (List.filter
                    (fun item -> Array.length item.label > 1)
                    prior.options))
          in
          [
            source (fun _ ->
                Immediate (Some (result ~from:0 ~update (items "a aha"))));
          ])
        (fun view clock _ ->
          type_ view "a";
          advance clock 10.;
          options "a aha" view;
          type_ view "h";
          options "aha" view);
      scenario 412 "preserves completion position when changes happen"
        ~doc:"\n\n" ~selection:(Editor_selection.single 2) (words "pow")
        (fun view clock _ ->
          start view;
          advance clock 50.;
          options "pow" view;
          change view ~insert:"woooooo" 0;
          accept view;
          expect "woooooo\n\npow" view);
      scenario 423 "selects the first snippet field and makes ${0} the final stop"
        (fun () -> [])
        (fun view _ _ ->
          Snippet.snippet (text "foo(${1:bar})${0}") view None ~from:0 ~to_:0;
          expect "foo(bar)" view;
          let main () = Editor_selection.main (Editor_state.selection (state view)) in
          let range = main () in
          let selected =
            Editor_state.slice_doc (state view) ~from:(Selection_range.from range)
              ~to_:(Selection_range.to_ range) ()
          in
          check_string "bar" (Utf16.to_utf8 selected);
          check
            (Snippet.next_snippet_field ~state:(state view)
               ~dispatch:(fun tr -> check (Host.Editor_view.dispatch view tr = Ok ())));
          let exit = main () in
          check (Selection_range.is_empty exit && Selection_range.from exit = 8));
    ]

  let keyboard_completion () =
    let producer context =
      Immediate
        (Some
           (result ~from:context.pos
              ~commit_characters:[ text "." ]
              (items "first second")))
    in
    with_view
      [ source producer ]
      (fun view clock _ ->
        let key ?(modifiers = Host.Keymap.no_modifiers) name =
          let payload : Host.Keymap.event =
            {
              key = Host.Keymap.key_of_name name;
              modifiers;
              base_key = None;
              shifted_key = None;
              is_modifier = false;
            }
          in
          Host.Editor_view.handle_event view
            (Host.View_event.create Host.View_event.keyboard payload)
        in
        check (key ~modifiers:{ Host.Keymap.no_modifiers with ctrl = true } " ");
        advance clock 50.;
        check (key "ArrowDown");
        check (View.selected_completion_index (state view) = Some 1);
        check (not (key "."));
        expect "second" view;
        type_ view ".";
        expect "second." view)

  let run_tests () =
    List.iter
      (fun scenario ->
        try scenario.run ()
        with exn ->
          failwith
            (Printf.sprintf "webtest-autocomplete.ts:%d (%s): %s" scenario.line
               scenario.title (Printexc.to_string exn)))
      scenarios;
    keyboard_completion ();
    Printf.printf "completion EditorView: %d pinned scenarios\n"
      (List.length scenarios)
end

let test_editor_source () =
  extra "editor language data resolves a snippet source at a UTF-16 cursor"
    (fun () ->
      let module S = Codemirror_ml_state in
      let module Data = S.Editor_state.Language_data in
      let template = Snippet.parse (text "call(${value})${}") in
      let bound =
        Editor.bind
          { run = fun host ->
              Editor.complete_from_list
                [ Editor.snippet_completion host template (item "call") ] }
      in
      let provider _ pos _ =
        if pos = 6 then [ [ Data.Value (Completion.language_data, bound) ] ]
        else []
      in
      let extra = S.Facet.of_ S.Editor_state.language_data provider in
      let selection = S.Editor_selection.single 6 in
      Editor_cases.with_view ~doc:"🌿\n ca" ~selection ~extra [] (fun view _ _ ->
          let state = Editor_cases.state view in
          let source = List.hd (Editor.sources_at state ~pos:6) in
          if source != bound then failwith "The source identity changed";
          let result = Option.get (ask (run_source source) state 6 Implicit) in
          let fallback _ ~from:_ ~to_:_ ~picked:_ =
            failwith "expected snippet application"
          in
          if result.from <> 4 then failwith (Printf.sprintf "Expected from 4, got %d" result.from);
          apply_to_range ~view ~insert:fallback (List.hd result.options)
            ~from:result.from ~to_:6;
          Editor_cases.expect "🌿\n call(value)" view;
          check (Option.is_some (Snippet.active_snippet (Editor_cases.state view)))))

let run_tests () =
  test_ranking ();
  test_sources ();
  test_text_application ();
  test_core_edges ();
  test_editor_source ();
  Printf.printf "completion: %d upstream cases, %d extra cases\n"
    !upstream_count !extra_count;
  Editor_cases.run_tests ()
