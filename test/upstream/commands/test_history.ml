(* Based on @codemirror/commands test/test-history.ts at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT). *)

open Codemirror_ml_state
open Codemirror_ml_commands.History
module History = Codemirror_ml_commands.History

let units s = Utf16.to_code_units (Utf16.of_utf8 s)
let text doc = Utf16.to_utf8 (Utf16.of_code_units doc)
let cursor = Editor_selection.single
let single anchor head = Editor_selection.single ~head anchor
let cursors positions = Editor_selection.create (List.map Selection_range.cursor positions)
let main = Editor_selection.main
let head = Selection_range.head
let anchor = Selection_range.anchor

type comment = { first : int; last : int; label : string }
type test_effect = Set of int | Add of comment | Remove of comment

let map_comment comment mapping =
  let first = Change_desc.map_pos mapping ~assoc:1 comment.first
  and last = Change_desc.map_pos mapping ~assoc:(-1) comment.last in
  if first >= last then None else Some { comment with first; last }

let effect_key = State_effect.define ~map:(fun item mapping ->
    match item with
    | Set _ -> Some item
    | Add c -> Option.map (fun c -> Add c) (map_comment c mapping)
    | Remove c -> Option.map (fun c -> Remove c) (map_comment c mapping)) ()

let value_field = State_field.define ~create:(fun _ -> 0)
    ~update:(fun value tr ->
      List.fold_left (fun value item ->
          match State_effect.get effect_key item with Some (Set n) -> n | _ -> value)
        value (Transaction.effects tr)) ()

let comments_field = State_field.define ~create:(fun _ -> [])
    ~update:(fun comments tr ->
      let comments = List.filter_map (fun c -> map_comment c (Change_set.desc (Transaction.changes tr))) comments in
      List.fold_left (fun comments item ->
          match State_effect.get effect_key item with
          | Some (Add c) -> c :: comments
          | Some (Remove c) -> List.filter (( <> ) c) comments
          | Some (Set _) | None -> comments)
        comments (Transaction.effects tr)
      |> List.stable_sort (fun a b -> compare a.first b.first)) ()

let invert_effects tr =
  let start = Transaction.start_state tr in
  let inverse = Change_set.inverted_desc (Transaction.changes tr) in
  List.filter_map (fun item ->
      match State_effect.map item inverse with
      | None -> None
      | Some item ->
          match State_effect.get effect_key item with
          | Some (Set _) -> Some (State_effect.of_ effect_key (Set (Editor_state.field start value_field)))
          | Some (Add c) -> Some (State_effect.of_ effect_key (Remove c))
          | Some (Remove c) -> Some (State_effect.of_ effect_key (Add c))
          | None -> None)
    (Transaction.effects tr)
  @ List.filter_map (fun c ->
      if Option.is_none (map_comment c (Change_set.desc (Transaction.changes tr))) then
        Some (State_effect.of_ effect_key (Add c))
      else None) (Editor_state.field start comments_field)

type view = {
  state : Editor_state.t;
  doc : int array;
  sel : Editor_selection.t;
  value : int;
  comments : comment list;
}

let observe state = {
  state;
  doc = Utf16.to_code_units (Editor_state.slice_doc state ());
  sel = Editor_state.selection state;
  value = Editor_state.field state value_field;
  comments = Editor_state.field state comments_field;
}

let extensions ?(config = History.default_config) ?(history = true) extra =
  Extension.group [
    Facet.of_ Editor_state.allow_multiple_selections true;
    State_field.extension value_field;
    State_field.extension comments_field;
    Facet.of_ History.inverted_effects invert_effects;
    (if history then History.history ~config () else Extension.empty);
    extra;
  ]

let create_units ?config ?history ?(selection = cursor 0) ?(extra = Extension.empty) doc =
  Editor_state.create ~doc:(Change_set.String (Utf16.of_code_units doc)) ~selection
    ~extensions:(extensions ?config ?history extra) ()
  |> observe

let create ?config ?history ?extra text =
  create_units ?config ?history ?extra (units text)

let change ?(time = 2000.) ?event ?isolate ?(tracked = true) ?selection
    ?(effects = []) specs view =
  let changes = Change_set.Specs (List.map (fun (from, to_, inserted) ->
      Change_set.Edit { from; to_ = Some to_; insert = Some (String (Utf16.of_code_units inserted)) }) specs) in
  let annotations =
    [Annotation.of_ Transaction.time time; Annotation.of_ Transaction.add_to_history tracked]
    @ (match isolate with None -> [] | Some kind -> [Annotation.of_ History.isolate_history kind])
  in
  Editor_state.update view.state [Transaction.spec ~changes ?selection
      ~effects:(List.map (State_effect.of_ effect_key) effects) ~annotations ?user_event:event ()]
  |> Transaction.state |> observe

let edit from_ to_ text = from_, to_, units text
let insert ?time ?event ?isolate ?tracked ?selection ?effects at text =
  change ?time ?event ?isolate ?tracked ?selection ?effects [ edit at at text ]
let type_ ?time chars view = insert ?time (Array.length view.doc) chars view
let receive ?to_ from_ chars =
  change ~tracked:false [ edit from_ (Option.value to_ ~default:from_) chars ]
let select ?event sel = change ?event ~selection:sel []
let isolate kind = change ~isolate:kind []

let replace_selection inserted view =
  Editor_state.update view.state [Editor_state.replace_selection view.state
      (Change_set.String (Utf16.of_utf8 inserted))]
  |> Transaction.state |> observe

let check expected actual =
  if expected <> actual then failwith "unexpected observation"
let check_doc expected view =
  let actual = text view.doc in
  if expected <> actual then failwith (Printf.sprintf "document expected %S, got %S" expected actual)
let check_head expected view = check expected (head (main view.sel))
let check_sel expected view = check true (Editor_selection.equal expected view.sel ())
let depth = function Undo -> History.undo_depth | Redo -> History.redo_depth
let can_select = function Undo -> History.can_undo_selection | Redo -> History.can_redo_selection
let check_depth direction expected view = check expected (depth direction view.state)
let check_can_select direction expected view = check expected (can_select direction view.state)

let run ?(success = true) ?(read_only = false) dir mode view =
  let state =
    if read_only then
      Editor_state.update view.state [Transaction.spec
          ~effects:[State_effect.of_ State_effect.append_config
            (Facet.of_ Editor_state.read_only_facet true)] ()]
      |> Transaction.state
    else view.state
  in
  let command = match dir, mode with
    | Undo, Changes_only -> History.undo | Redo, Changes_only -> History.redo
    | Undo, Selection_first -> History.undo_selection | Redo, Selection_first -> History.redo_selection
  in
  let dispatched = ref None in
  let handled = command ~state ~dispatch:(fun tr -> dispatched := Some tr) in
  check success handled;
  match !dispatched with
  | None -> observe state
  | Some tr ->
      check true (Transaction.scroll_into_view tr);
      let name = match dir with Undo -> "undo" | Redo -> "redo" in
      let event = Option.get (Transaction.annotation tr Transaction.user_event) in
      check true (event = name || mode = Selection_first && event = "select." ^ name);
      observe (Transaction.state tr)

let undo ?success view = run ?success Undo Changes_only view
let redo ?success view = run ?success Redo Changes_only view
let undo_selection view = run Undo Selection_first view
let redo_selection view = run Redo Selection_first view
let rec repeat n f value = if n = 0 then value else repeat (n - 1) f (f value)
let undo_once view = undo view
let redo_once view = redo view

let json_fields = [ "history", State_field.Field History.history_field ]
let save view = Editor_state.to_json ~fields:json_fields view.state
let restore json = Editor_state.from_json ~fields:json_fields
    ~extensions:(extensions Extension.empty) json |> observe

let rec equal_json a b =
  match a, b with
  | Json.String a, Json.String b -> Utf16.equal a b
  | Json.Array a, Json.Array b ->
      List.length a = List.length b && List.for_all2 equal_json a b
  | Json.Object a, Json.Object b ->
      List.length a = List.length b && List.for_all (fun (key, value) ->
        match List.assoc_opt key b with Some other -> equal_json value other | None -> false) a
  | _ -> a = b

let history_cases =
  [
    ( "allows to undo a change",
      fun () ->
        let state = create "" |> type_ "newtext" |> undo in
        check_doc "" state );
    ( "allows to undo nearby changes in one change",
      fun () ->
        let state = create "" |> type_ "new" |> type_ "text" |> undo in
        check_doc "" state );
    ( "allows to redo a change",
      fun () ->
        let state = create "" |> type_ "newtext" |> undo |> redo in
        check_doc "newtext" state );
    ( "allows to redo nearby changes in one change",
      fun () ->
        let state = create "" |> type_ "new" |> type_ "text" |> undo |> redo in
        check_doc "newtext" state );
    ( "puts the cursor after the change on redo",
      fun () ->
        let state = create "one\n\ntwo" |> insert ~selection:(cursor 4) 3 "!" in
        let state =
          state |> select (cursor (Array.length state.doc)) |> undo |> redo
        in
        check_head 4 state );
    ( "restores selection on undo-redo-undo",
      fun () ->
        let state =
          create "1\n2\n3"
          |> select (cursor 5)
          |> insert ~selection:(cursor 6) 5 "."
          |> select (cursor 0)
          |> undo
        in
        check_head 5 state;
        let state = state |> select (cursor 0) |> redo in
        check_head 6 state;
        check_head 5 (state |> select (cursor 0) |> undo) );
    ( "tracks multiple levels of history",
      fun () ->
        let state =
          create "one" |> type_ "new" |> type_ "text" |> insert 0 "some"
        in
        check_doc "someonenewtext" state;
        let state = undo state in
        check_doc "onenewtext" state;
        let state = undo state in
        check_doc "one" state;
        let state = redo state in
        check_doc "onenewtext" state;
        let state = redo state in
        check_doc "someonenewtext" state;
        check_doc "onenewtext" (undo state) );
    ( "starts a new event when newGroupDelay elapses",
      fun () ->
        let config = History.configure ~new_group_delay_ms:1000. () in
        let state =
          create ~config "" |> type_ ~time:1000. "a" |> type_ ~time:1600. "b"
        in
        check_depth Undo 1 state;
        let state = type_ ~time:2700. "c" state in
        check_depth Undo 2 state;
        check_depth Undo 2 (state |> undo |> type_ ~time:2800. "d") );
    ( "supports a custom join predicate",
      fun () ->
        let join_to_event tr adjacent =
          let space = ref false in
          Change_set.iter_changes (Transaction.changes tr)
            (fun _ _ _ _ inserted ->
              let s = Text.to_string inserted in
              if Utf16.length s > 0 && Utf16.get s 0 = 32 then space := true);
          adjacent && not !space
        in
        let config = History.configure ~join_to_event () in
        let state =
          List.fold_left
            (fun state s -> type_ s state)
            (create ~config "")
            [ "a"; "b"; " "; "c"; "d" ]
        in
        check_doc "ab cd" state;
        let state = undo state in
        check_doc "ab" state;
        check_doc "" (undo state) );
    ( "allows changes that aren't part of the history",
      fun () ->
        let state =
          create "" |> type_ "hello" |> receive 0 "oops" |> receive 9 "!"
          |> undo
        in
        check_doc "oops!" state );
    ( "doesn't get confused by an undo not adding any redo item",
      fun () ->
        ignore
          (create "ab" |> insert 1 "cd" |> receive ~to_:4 0 "123"
         |> undo ~success:false |> redo ~success:false) );
    ( "accurately maps changes through each other",
      fun () ->
        let state =
          create "123"
          |> change [ edit 0 1 "ab"; edit 1 2 "cd"; edit 2 3 "ef" ]
          |> receive 2 "!!!!!!!!" |> undo |> redo
        in
        check_doc "ab!!!!!!!!cdef" state );
    ( "can handle complex editing sequences",
      fun () ->
        let state =
          create "" |> type_ "hello" |> isolate Before |> type_ "!"
          |> receive 0 "...." |> insert 2 "\n\n"
        in
        check_doc "..\n\n..hello!" state;
        let state = state |> receive 1 "\n\n" |> undo |> undo in
        check_doc ".\n\n...hello" state;
        check_doc ".\n\n..." (undo state) );
    ( "supports overlapping edits",
      fun () ->
        let state =
          create "" |> type_ "hello" |> isolate Before |> change [ edit 0 5 "" ]
        in
        check_doc "" state;
        let state = undo state in
        check_doc "hello" state;
        check_doc "" (undo state) );
    ( "supports overlapping edits that aren't collapsed",
      fun () ->
        let state =
          create "" |> receive 0 "h" |> type_ "ello" |> isolate Before
          |> change [ edit 0 5 "" ]
        in
        check_doc "" state;
        let state = undo state in
        check_doc "hello" state;
        check_doc "h" (undo state) );
    ( "supports overlapping unsynced deletes",
      fun () ->
        let state =
          create "" |> type_ "hi" |> isolate Before |> type_ "hello"
          |> receive ~to_:7 0 ""
        in
        check_doc "" state;
        check_doc "" (undo ~success:false state) );
    ( "can go back and forth through history multiple times",
      fun () ->
        let state =
          create "" |> type_ "one" |> type_ " two" |> isolate Before
          |> type_ " three" |> insert 0 "zero " |> isolate Before
          |> insert 0 "\n\n" |> insert 0 "top"
        in
        ignore
          (repeat 3
             (fun state ->
               let state = repeat 4 undo_once state in
               check_doc "" state;
               let state = repeat 4 redo_once state in
               check_doc "top\n\nzero one two three" state;
               state)
             state) );
    ( "supports non-tracked changes next to tracked changes",
      fun () ->
        check_doc "zzz"
          (create "" |> type_ "o" |> insert 0 "\n\n" |> receive 3 "zzz" |> undo)
    );
    ( "can go back and forth through history when preserving items",
      fun () ->
        let state =
          create "" |> type_ "one" |> type_ " two" |> isolate Before
        in
        let state =
          state
          |> receive (Array.length state.doc) "xxx"
          |> type_ " three" |> insert 0 "zero " |> isolate Before
          |> insert 0 "\n\n" |> insert 0 "top" |> receive 0 "yyy"
        in
        ignore
          (repeat 3
             (fun state ->
               let state = repeat 4 undo_once state in
               check_doc "yyyxxx" state;
               let state = repeat 4 redo_once state in
               check_doc "yyytop\n\nzero one twoxxx three" state;
               state)
             state) );
    ( "restores selection on undo",
      fun () ->
        let state =
          create "" |> type_ "hi" |> isolate Before |> select (single 0 2)
        in
        let expected = state.sel in
        let state = change [ edit 0 2 ""; edit 0 0 "hello" ] state in
        let redo_expected = state.sel in
        let state = undo state in
        check_sel expected state;
        check_sel redo_expected (redo state) );
    ( "restores the selection before the first change in an item (#46)",
      fun () ->
        let state =
          create ""
          |> insert ~selection:(cursor 1) 0 "a"
          |> insert ~selection:(cursor 2) 1 "b"
          |> undo
        in
        check_doc "" state;
        check 0 (anchor (main state.sel)) );
    ( "doesn't merge document changes if there's a selection change in between",
      fun () ->
        let state =
          create "" |> type_ "hi"
          |> select (single 0 2)
          |> replace_selection "hello"
        in
        check_depth Undo 2 state );
    ( "rebases selection on undo",
      fun () ->
        let state =
          create "" |> type_ "hi" |> isolate Before
          |> select (single 0 2)
          |> insert 0 "hello" |> receive 0 "---" |> undo
        in
        check 5 (head (List.hd (Editor_selection.ranges state.sel))) );
    ( "supports querying for the undo and redo depth",
      fun () ->
        let depths (u, r) state =
          check_depth Undo u state;
          check_depth Redo r state
        in
        let state = create "" |> type_ "a" in
        depths (1, 0) state;
        let state = receive 0 "b" state in
        depths (1, 0) state;
        let state = undo state in
        depths (0, 1) state;
        depths (1, 0) (redo state) );
    ( "all functions gracefully handle EditorStates without history",
      fun () ->
        let state = create ~history:false "" in
        check_depth Undo 0 state;
        check_depth Redo 0 state;
        ignore (state |> undo ~success:false |> redo ~success:false) );
    ( "truncates history",
      fun () ->
        let config = History.configure ~min_depth:10 () in
        let state =
          repeat 40
            (fun s -> s |> type_ "a" |> isolate Before)
            (create ~config "")
        in
        check true (History.undo_depth state.state < 40) );
    ( "doesn't undo selection-only transactions",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        check_head 2 (state |> select (cursor 2) |> undo ~success:false) );
    ( "isolates transactions when asked to",
      fun () ->
        let state =
          create ""
          |> insert ~isolate:After 0 "a"
          |> insert 1 "a"
          |> insert ~isolate:After 2 "c"
          |> insert 3 "d" |> insert ~isolate:Full 4 "e" |> insert 5 "f"
        in
        check_depth Undo 5 state );
    ( "can group events around a non-history transaction",
      fun () ->
        let state =
          create "" |> insert 0 "a" |> receive 1 "b" |> insert 1 "c" |> undo
        in
        check_doc "b" state );
    ( "properly maps selections through non-history changes",
      fun () ->
        let state =
          create "abc"
          |> select (cursors [ 0; 1; 2 ])
          |> change [ edit 0 3 "d" ]
          |> change ~tracked:false [ edit 0 0 "x"; edit 1 1 "y" ]
          |> undo
        in
        check_doc "xabcy" state;
        check [ 0; 2; 3 ] (List.map (fun r -> Selection_range.from r) (Editor_selection.ranges state.sel)) );
    ( "restores selection on redo",
      fun () ->
        let state =
          create "a\nb\nc\n"
          |> select (cursors [ 1; 3; 5 ])
          |> replace_selection "-"
          |> select (cursor 0)
          |> undo
          |> select (cursor 0)
          |> redo
        in
        check [ 2; 5; 8 ] (List.map head (Editor_selection.ranges state.sel)) );
  ]

let selection_cases =
  [
    ( "allows to undo a change",
      fun () -> check_doc "" (create "" |> type_ "newtext" |> undo_selection) );
    ( "allows to undo selection-only transactions",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        check_head 0 (state |> select (cursor 2) |> undo_selection) );
    ( "merges selection-only transactions from keyboard",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let select = select ~event:"select" in
        check_head 0
          (state
          |> select (cursor 2)
          |> select (cursor 3)
          |> select (cursor 1)
          |> undo_selection) );
    ( "doesn't merge selection-only transactions from other sources",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let state =
          state
          |> select (cursor 2)
          |> select (cursor 3)
          |> select (cursor 1)
          |> undo_selection
        in
        check_head 3 state;
        let state = undo_selection state in
        check_head 2 state;
        check_head 0 (undo_selection state) );
    ( "doesn't merge selection-only transactions if they change the number of \
       selections",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let select = select ~event:"select" in
        let state =
          state
          |> select (cursor 2)
          |> select (cursors [ 1; 3 ])
          |> select (cursor 1)
          |> undo_selection
        in
        check 2 (List.length (Editor_selection.ranges state.sel));
        check_head 0 (undo_selection state) );
    ( "doesn't merge selection-only transactions if a selection changes empty \
       state",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        let select = select ~event:"select" in
        let state =
          state
          |> select (cursor 2)
          |> select (single 2 3)
          |> select (cursor 1)
          |> undo_selection
        in
        check 2 (anchor (main state.sel));
        check_head 3 state;
        check_head 0 (undo_selection state) );
    ( "allows to redo a change",
      fun () ->
        check_doc "newtext"
          (create "" |> type_ "newtext" |> undo_selection |> redo_selection) );
    ( "allows to redo selection-only transactions",
      fun () ->
        let state = create "abc" in
        check_head 0 state;
        check_head 2
          (state |> select (cursor 2) |> undo_selection |> redo_selection) );
    ( "only changes selection",
      fun () ->
        let state = create "" |> type_ "hi" |> isolate Before in
        let selection = state.sel in
        let state = select (single 0 2) state in
        let selection_2 = state.sel in
        let state = undo_selection state in
        check_sel selection state;
        check_doc "hi" state;
        let state = redo_selection state in
        check_sel selection_2 state;
        let state = state |> replace_selection "hello" |> undo_selection in
        check_sel selection_2 state;
        check_head 5 (redo state) );
    ( "can undo a selection through remote changes",
      fun () ->
        let state = create "" |> type_ "hello" in
        let selection = state.sel in
        let state =
          state |> select (single 0 2) |> receive 0 "oops" |> receive 9 "!"
        in
        check_sel (single 4 6) state;
        let state = undo_selection state in
        check_doc "oopshello!" state;
        check_sel selection state );
    ( "preserves text inserted inside a change",
      fun () ->
        check_doc "x" (create "" |> type_ "1234" |> receive 2 "x" |> undo) );
    ( "can be queried",
      fun () ->
        let state = create "abc" in
        check_can_select Undo false state;
        check_can_select Redo false state;
        let state = select (cursor 3) state in
        check_can_select Undo true state;
        check_can_select Redo false state;
        let state = undo_selection state in
        check_can_select Undo false state;
        check_can_select Redo true state );
  ]

let comments_string state =
  String.concat ","
    (List.map (fun c -> Printf.sprintf "%s@%d" c.label c.first) state.comments)

let comment first last label = Add { first; last; label }

let effect_cases =
  [
    ( "includes inverted effects in the history",
      fun () ->
        let set value = change ~isolate:Before ~effects:[ Set value ] [] in
        let state = create "" |> set 10 |> set 20 in
        check 20 state.value;
        let state = undo state in
        check 10 state.value;
        let state = undo state in
        check 0 state.value;
        let state = redo state in
        check 10 state.value;
        let state = redo state in
        check 20 state.value;
        let state = undo state in
        check 10 state.value;
        check 20 (redo state).value );
    ( "can map effects",
      fun () ->
        let state =
          create "one two foo"
          |> change ~isolate:Full ~effects:[ comment 0 3 "c1" ] []
        in
        check "c1@0" (comments_string state);
        let state =
          state
          |> change ~isolate:Full
               ~effects:[ comment 6 9 "c2" ]
               [ edit 3 4 "---" ]
        in
        check "c1@0,c2@6" (comments_string state);
        let state = receive 0 "---" state in
        check "c1@3,c2@9" (comments_string state);
        let state = undo state in
        check_doc "---one two foo" state;
        check "c1@3" (comments_string state);
        let state = undo state in
        check "" (comments_string state);
        let state = redo state in
        check "c1@3" (comments_string state);
        let state = redo state in
        check "c1@3,c2@9" (comments_string state);
        check_doc "---one---two foo" state;
        let state =
          state |> undo |> receive ~to_:11 10 "---"
          |> change ~isolate:Full ~effects:[ comment 13 16 "c3" ] []
        in
        check "c1@3,c3@13" (comments_string state);
        let state = undo state in
        check_doc "---one two---foo" state;
        check "c1@3" (comments_string state);
        check "c1@3,c3@13" (comments_string (redo state)) );
    ( "can restore comments lost through deletion",
      fun () ->
        let state =
          create "123456"
          |> change ~isolate:Full ~effects:[ comment 3 5 "c1" ] []
          |> change [ edit 2 6 "" ]
        in
        check "" (comments_string state);
        check "c1@3" (comments_string (undo state)) );
  ]

let snapshot_case =
  ( "survives serialization",
    fun () ->
      let state =
        create "abcd" |> change [ edit 3 4 "" ] |> insert 0 "d" |> undo
      in
      let state = restore (save state) in
      check_doc "abc" state;
      let state = redo state in
      check_doc "dabc" state;
      check_doc "abcd" (state |> undo |> undo) )

let supplemental_cases =
  [
    ( "uses a strict time cutoff and dotted user-event families",
      fun () ->
        let examples =
          [
            (499., None, 1);
            (500., None, 2);
            (499., Some "input.type.custom", 1);
            (499., Some "delete.backward", 1);
            (499., Some "input.typewriter", 2);
            (499., Some "input.paste", 2);
            (499., Some "deleteAll", 2);
          ]
        in
        List.iter
          (fun (delay, event, depth) ->
            let state =
              create "" |> insert ~time:2000. 0 "a"
              |> insert ~time:(2000. +. delay) ?event 1 "b"
            in
            check_depth Undo depth state)
          examples );
    ( "only composition updates bypass time, selection, and join checks",
      fun () ->
        let config = History.configure ~join_to_event:(fun _ _ -> false) () in
        let start = create ~config "xy" |> insert 2 "a" |> select (cursor 1) in
        let compose name = start |> insert ~time:3000. ~event:name 0 "b" in
        let update = compose "input.type.compose" in
        check_depth Undo 1 update;
        check_can_select Undo false update;
        check_doc "xy" (undo update);
        check_depth Undo 2 (compose "input.type.compose.start");
        check_depth Undo 2 (compose "input.type.compose.subtype") );
    ( "untracked isolation applies before rebase",
      fun () ->
        List.iter
          (fun (isolation, expected_depth) ->
            let state =
              create "zz" |> insert 2 "a"
              |> insert ~isolate:isolation ~tracked:false 0 "r"
              |> insert 4 "b"
            in
            check_depth Undo expected_depth state)
          [ (After, 1); (Before, 2); (Full, 2) ] );
    ( "moves selection snapshots to the sentinel when the last effect is lost",
      fun () ->
        let state =
          create "word"
          |> select (cursor 4)
          |> change ~effects:[ comment 1 2 "gone" ] []
          |> select (cursor 0)
        in
        check_depth Undo 1 state;
        let state = receive ~to_:3 0 "" state in
        check "" (comments_string state);
        check_depth Undo 0 state;
        let state = undo_selection state in
        check_head 1 state;
        check_head 0 (undo_selection state) );
    ( "selection commands remain available in read-only mode",
      fun () ->
        let state =
          create "" |> insert ~selection:(cursor 1) 0 "a" |> select (cursor 0)
        in
        let state =
          run ~read_only:true ~success:false Undo Changes_only state
        in
        let state = run ~read_only:true Undo Selection_first state in
        check_head 1 state;
        check_doc "a" state;
        let state = run ~read_only:true Undo Selection_first state in
        check_doc "" state;
        check_doc "a" (run ~read_only:true Redo Selection_first state) );
    ( "replays a change that splits a surrogate pair in UTF-16 units",
      fun () ->
        let initial =
          create_units ~selection:(single 3 1) [| 0x61; 0xd83d; 0xde00; 0x62 |]
        in
        let state = change [ edit 1 2 "" ] initial in
        check [| 0x61; 0xde00; 0x62 |] state.doc;
        let state = state |> receive 2 "x" |> undo in
        check [| 0x61; 0xd83d; 0xde00; 0x78; 0x62 |] state.doc;
        check_sel (single 3 1) state;
        check [| 0x61; 0xde00; 0x78; 0x62 |] (redo state).doc );
    ( "retains the latest 201 selection snapshots and deduplicates",
      fun () ->
        let state = create (String.make 202 'x') in
        let state =
          List.fold_left
            (fun s n -> select (cursor n) s)
            state
            (List.init 202 (( + ) 1))
        in
        let state = state |> select (cursor 202) |> select (cursor 202) in
        let state = repeat 201 undo_selection state in
        check_head 2 state;
        check_can_select Undo false state );
    ( "restoration keeps the event slot and discards transient effects",
      fun () ->
        let state = create "" |> change ~effects:[ Set 10 ] [] in
        let state = Editor_state.from_json ~fields:json_fields
            ~extensions:(extensions (State_field.init value_field (fun _ -> state.value)))
            (save state) |> observe in
        check_depth Undo 1 state;
        let state = undo state in
        check 10 state.value;
        check_depth Undo 0 state;
        check_depth Redo 0 state;
        check_can_select Redo true state );
    ( "combines explicit history settings across extensions",
      fun () ->
        let a =
          History.configure ~min_depth:4 ~new_group_delay_ms:1000.
            ~join_to_event:(fun _ _ -> false)
            ()
        and b =
          History.configure ~min_depth:8 ~new_group_delay_ms:500.
            ~join_to_event:(fun _ adjacent -> not adjacent)
            ()
        in
        let config = History.combine_config [ a; b ] in
        let start = create ~config:a ~extra:(History.history ~config:b ()) "gap"
          |> insert ~time:2000. 0 "a" in
        check_depth Undo 1 (start |> insert ~time:2499. 4 "b");
        check_depth Undo 2 (start |> insert ~time:2500. 4 "b");
        let pruned =
          repeat 29 (fun s -> type_ "a" (isolate Before s)) (create ~config "")
        in
        check_depth Undo 10 pruned );
    ( "selection-only updates preserve redo and tracked edits discard it",
      fun () ->
        let state =
          create "a"
          |> insert ~selection:(cursor 2) 1 "b"
          |> undo
          |> select (cursor 1)
        in
        check_depth Redo 1 state;
        let state = insert 0 "c" state in
        check_depth Redo 0 state;
        ignore (redo ~success:false state) );
  ]

let integration_cases =
  [
    ( "document replay bypasses change and transaction filters",
      fun () ->
        let state = create "base" |> insert 4 "!" in
        let blocked = Extension.group [
          Facet.of_ Editor_state.change_filter (fun _ -> Editor_state.Cancel);
          Facet.of_ Editor_state.transaction_filter (fun _ -> failwith "replay was filtered");
        ] in
        let state = Editor_state.update state.state [Transaction.spec ~filter:false
            ~effects:[State_effect.of_ State_effect.append_config blocked] ()]
          |> Transaction.state |> observe in
        let state = undo state in
        check_doc "base" state;
        check_doc "base!" (redo state) );
    ( "selection replay uses resolved filters and records the actual opposite selection",
      fun () ->
        let filter tr =
          if Transaction.is_user_event tr "select.undo" then
            Editor_state.Specs [Transaction.as_spec tr; Transaction.spec ~selection:(cursor 3) ()]
          else Editor_state.Transaction tr
        in
        let state = create ~extra:(Facet.of_ Editor_state.transaction_filter filter) "abcdef"
          |> select (cursor 2) |> select (cursor 4) |> undo_selection in
        check_head 3 state;
        check_head 4 (redo_selection state);
        check_depth Undo 0 state );
    ( "inverters observe resolved transactions and extender effects in facet order",
      fun () ->
        let observed = ref [] in
        let capture tag tr =
          if Transaction.is_user_event tr "input.paste" then (
            check "resolvedabc" (Utf16.to_utf8 (Text.to_string (Transaction.new_doc tr)));
            check "abc" (Utf16.to_utf8 (Text.to_string (Editor_state.doc (Transaction.start_state tr))));
            (* Release State resolves filter specs recursively, extending once
               inside that resolution and once after the outer filter pass. *)
            check [Some (Set 7); Some (Set 7)]
              (List.map (State_effect.get effect_key) (Transaction.effects tr));
            observed := !observed @ [tag]);
          []
        in
        let filter tr =
          if Transaction.is_user_event tr "input.type" then
            Editor_state.Specs [Transaction.spec
              ~changes:(Change_set.Edit { from = 0; to_ = None; insert = Some (String (Utf16.of_utf8 "resolved")) })
              ~user_event:"input.paste" ()]
          else Editor_state.Transaction tr
        in
        let extender tr =
          if Transaction.is_user_event tr "input.paste" then
            Some { Editor_state.added_effects = [State_effect.of_ effect_key (Set 7)]; added_annotations = [] }
          else None
        in
        let state = create ~extra:(Extension.group [
            Facet.of_ Editor_state.transaction_filter filter;
            Facet.of_ Editor_state.transaction_extender extender;
            Facet.of_ History.inverted_effects (capture 1);
            Facet.of_ History.inverted_effects (capture 2);
          ]) "abc" |> insert ~event:"input.type" 0 "ignored" in
        check [1; 2] !observed;
        check 7 state.value;
        let state = undo state in
        check 0 state.value;
        check_doc "abc" state;
        let state = redo state in
        check 7 state.value;
        check_doc "resolvedabc" state );
    ( "a cancelled edit leaves history empty",
      fun () ->
        let state = create ~extra:(Facet.of_ Editor_state.change_filter (fun _ -> Editor_state.Cancel)) "abc"
          |> insert 0 "ignored" in
        check_doc "abc" state;
        check_depth Undo 0 state;
        ignore (undo ~success:false state) );
    ( "the history field works independently with default configuration",
      fun () ->
        let state = Editor_state.create ~extensions:(State_field.extension History.history_field) () in
        let state = Editor_state.update state [Transaction.spec
            ~changes:(Change_set.Edit { from = 0; to_ = None; insert = Some (String (Utf16.of_utf8 "a")) }) ()]
          |> Transaction.state in
        check 1 (History.undo_depth state);
        check true (History.undo ~state ~dispatch:(fun tr -> check 0 (Text.length (Transaction.new_doc tr)))) );
    ( "JSON encodes exact upstream event keys and selection sentinels",
      fun () ->
        let state = create "ab" |> select (cursor 2) |> insert 1 "X" in
        let selection n = Editor_selection.to_json (cursor n) in
        let expected = Json.Object [
          "done", Json.Array [
            Json.Object ["selectionsAfter", Json.Array [selection 0]];
            Json.Object ["changes", Json.Array [Json.Int 1; Json.Array [Json.Int 1]; Json.Int 1];
              "startSelection", selection 2; "selectionsAfter", Json.Array []];
          ];
          "undone", Json.Array [];
        ] in
        let json = save state in
        let actual = match json with Json.Object fields -> List.assoc "history" fields | _ -> assert false in
        check true (equal_json expected actual);
        let state = restore json |> undo in
        check_doc "ab" state;
        check_head 2 state;
        check_head 0 (undo_selection state) );
    ( "JSON retains rebased mappings in both branches and lone surrogate payloads",
      fun () ->
        let initial = create_units [|0xd800; 0x61; 0xdc00|] in
        let state = initial |> change [0, 1, [||]] |> isolate Before
          |> insert 1 "x" |> receive 0 "remote" |> undo in
        let saved = save state in
        let restored = restore saved in
        check true (equal_json saved (save restored));
        let expected = state |> redo |> undo |> undo in
        let actual = restored |> redo |> undo |> undo in
        if expected.doc <> actual.doc then failwith "restored replay differs";
        let final = [|0x72; 0x65; 0x6d; 0x6f; 0x74; 0x65; 0xd800; 0x61; 0xdc00|] in
        if final <> actual.doc then
          failwith (String.concat "," (List.map string_of_int (Array.to_list actual.doc))) );
    ( "JSON rejects a misplaced selection sentinel",
      fun () ->
        let selection = Editor_selection.to_json (cursor 0) in
        let sentinel = Json.Object ["selectionsAfter", Json.Array []] in
        let event = Json.Object [
          "changes", Json.Array [Json.Int 1; Json.Array [Json.Int 1]];
          "startSelection", selection;
          "selectionsAfter", Json.Array [];
        ] in
        let invalid = Json.Object [
          "doc", Json.String (Utf16.of_utf8 "ab"); "selection", selection;
          "history", Json.Object [
            "done", Json.Array [event; sentinel]; "undone", Json.Array []];
        ] in
        check true (try ignore (restore invalid); false with Invalid_argument _ -> true) );
  ]

let compatibility_history_case () =
  let open Codemirror_ml_state in
  let module State_history = Codemirror_ml_commands.State_history in
  let marker : int option State_effect.key =
    State_effect.define
      ~map:(fun value mapping ->
        Some (Option.map (Change_desc.map_pos mapping) value))
      ()
  in
  let marker_field =
    State_field.define
      ~create:(fun _ -> None)
      ~update:(fun previous tr ->
        match
          List.find_map (State_effect.get marker) (Transaction.effects tr)
        with
        | Some value -> value
        | None ->
            let mapping = Change_set.desc (Transaction.changes tr) in
            Option.map (Change_desc.map_pos mapping) previous)
      ()
  in
  let invert_marker tr =
    if List.exists (State_effect.is marker) (Transaction.effects tr) then
      [
        State_effect.of_ marker
          (Editor_state.field (Transaction.start_state tr) marker_field);
      ]
    else []
  in
  let is_replay tr =
    Transaction.is_user_event tr "undo" || Transaction.is_user_event tr "redo"
  in
  let replay_seen = Annotation.define () in
  let extensions =
    Extension.group
      [
        State_history.history ();
        State_field.extension marker_field;
        Facet.of_ State_history.inverted_effects invert_marker;
        Facet.of_ Editor_state.change_filter (fun tr ->
            if is_replay tr then Editor_state.Cancel else Editor_state.Allow);
        Facet.of_ Editor_state.transaction_filter (fun tr ->
            if is_replay tr then Editor_state.Specs []
            else Editor_state.Transaction tr);
        Facet.of_ Editor_state.transaction_extender (fun tr ->
            if is_replay tr then
              Some
                {
                  added_effects = [];
                  added_annotations = [ Annotation.of_ replay_seen () ];
                }
            else None);
      ]
  in
  let str value = Change_set.String (Utf16.of_utf8 value) in
  let state =
    Editor_state.create ~doc:(str "word")
      ~selection:(Editor_selection.single 1)
      ~extensions
      ~clock:(fun () -> 2000.)
      ()
  in
  let insert ?(annotations = []) ?(effects = []) ?selection at text state =
    let changes =
      Change_set.Edit { from = at; to_ = None; insert = Some (str text) }
    in
    let spec = Transaction.spec ~changes ~annotations ~effects ?selection () in
    Transaction.state (Editor_state.update state [ spec ])
  in
  let receive at text =
    insert
      ~annotations:
        [
          Annotation.of_ Transaction.add_to_history false;
          Annotation.of_ Transaction.remote true;
        ]
      at text
  in
  let check_state text head marker state =
    check text (Utf16.to_utf8 (Editor_state.slice_doc state ()));
    let selection = Editor_state.selection state in
    check head (Selection_range.head (Editor_selection.main selection));
    check marker (Editor_state.field state marker_field)
  in
  let replay command user_event state =
    let tr = Option.get (command state) in
    check true (Transaction.start_state tr == state);
    check (Some user_event) (Transaction.annotation tr Transaction.user_event);
    check (Some ()) (Transaction.annotation tr replay_seen);
    check true (Transaction.scroll_into_view tr);
    Transaction.state tr
  in
  let production_undo state =
    let result = ref None in
    check true (Codemirror_ml_commands.History.undo ~state ~dispatch:(fun tr -> result := Some tr));
    !result
  in
  let undo state = replay production_undo "undo" state
  and redo state = replay State_history.redo "redo" state in
  let state =
    state
    |> insert ~selection:(Editor_selection.single 5) 4 "a"
    |> insert ~selection:(Editor_selection.single 6) 5 "b"
    |> insert
         ~annotations:[ Annotation.of_ State_history.isolate_history Full ]
         ~effects:[ State_effect.of_ marker (Some 6) ]
         ~selection:(Editor_selection.single 7)
         6 "c"
    |> receive 0 "R"
  in
  check_state "Rwordabc" 8 (Some 7) state;
  let state = undo state in
  check_state "Rwordab" 7 None state;
  let state = undo state in
  check_state "Rword" 2 None state;
  check true (Option.is_none (State_history.undo state));
  let state = state |> receive 0 "S" |> redo |> redo in
  check_state "SRwordabc" 9 (Some 8) state;
  check true (Option.is_none (State_history.redo state))

let run_cases group cases =
  List.iter
    (fun (name, test) ->
      try test ()
      with exn ->
        failwith (group ^ " / " ^ name ^ ": " ^ Printexc.to_string exn))
    cases

let () =
  run_cases "history" history_cases;
  run_cases "history / undoSelection" selection_cases;
  run_cases "history / effects" effect_cases;
  run_cases "history / JSON" [ snapshot_case ];
  run_cases "history / supplemental" supplemental_cases;
  let integration_cases =
    ("rebases grouped and isolated history across both public entry points",
     compatibility_history_case) :: integration_cases
  in
  run_cases "history / production integration" integration_cases;
  Printf.printf
    "Passed %d direct upstream history cases, 1 JSON case, %d \
     supplemental cases, and %d production integration cases\n\
     %!"
    (List.length history_cases
    + List.length selection_cases
    + List.length effect_cases)
    (List.length supplemental_cases)
    (List.length integration_cases)
