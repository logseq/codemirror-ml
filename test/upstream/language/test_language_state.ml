(* Adapted cases from @codemirror/language test/test-syntax.ts and language.ts
   at 21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module S = Codemirror_ml_state
module State = S.Editor_state
module Data = Language.Data
module Context = Parse_context
module Worker = Language.Parse_worker

let text = S.Utf16.of_utf8
let range from to_ = Range.make ~from ~to_
let check name condition = if not condition then failwith name

let state ?extensions doc =
  State.create ?extensions ~doc:(S.Change_set.String (text doc)) ()

let apply state spec = S.Transaction.state (State.update state [ spec ])

let edit from to_ insert =
  S.Change_set.Edit
    { from; to_ = Some to_; insert = Some (S.Change_set.String (text insert)) }

let node_type ?(top = false) ?(props = []) id name =
  Node_type.define ~name ~top ~props id

let leaf ty length = Tree.make ty [||] ~length

let top_with_data ?(props = []) id name data =
  node_type ~top:true id name
    ~props:
      (Node_type.Binding (Node_prop.bind Language.language_data_prop data)
      :: props)

let parser_direct tree =
  Parser.create (fun input _ _ ->
      Partial_parse.create
        ~parsed_pos:(fun () -> Input.length input)
        ~stop_at:(fun _ -> ())
        ~advance:(fun () -> Partial_parse.Done (tree input)))

let parser_steps ?(on_start = fun _ _ -> ()) ?(on_advance = fun _ -> ())
    ?(reuse = false) ~step build =
  Parser.create (fun input fragments _ ->
      on_start input fragments;
      let length = Input.length input in
      let parsed = ref 0 and limit = ref length in
      let reusable_end =
        if reuse then
          List.fold_left
            (fun last (f : Fragment.t) -> max last f.to_)
            0 fragments
        else 0
      in
      Partial_parse.create
        ~parsed_pos:(fun () -> !parsed)
        ~stop_at:(fun pos -> limit := pos)
        ~advance:(fun () ->
          on_advance !parsed;
          parsed := min !limit (max reusable_end (!parsed + step));
          if !parsed < !limit then Partial_parse.More
          else Partial_parse.Done (build input !limit)))

let script = node_type ~top:true 1 "Script"
let variable_declaration = node_type 2 "VariableDeclaration"
let let_token = node_type 3 "let"
let variable_definition = node_type 4 "VariableDefinition"
let equals = node_type 5 "Equals"
let number = node_type 6 "Number"

let make_script input length =
  let prefix =
    Input.Text.to_wtf8 (Input.read input ~from:0 ~to_:(min length 10))
  in
  let children =
    if prefix = "let x = 10" then
      [|
        (0, Tree.Node (leaf let_token 3));
        (4, Tree.Node (leaf variable_definition 1));
        (6, Tree.Node (leaf equals 1));
        (8, Tree.Node (leaf number 2));
      |]
    else if length >= 3 && String.sub prefix 0 3 = "let" then
      [|
        (0, Tree.Node (leaf let_token 3));
        (3, Tree.Node (leaf variable_definition 1));
      |]
    else [||]
  in
  Tree.make script
    [| (0, Tree.Node (Tree.make variable_declaration children ~length)) |]
    ~length

let test_can_parse_a_document () =
  let initial = state "let x = 10" in
  let context =
    Context.create
      (parser_steps ~step:4 make_script)
      initial ~viewport:(range 0 10)
  in
  check "ParseContext can parse a document"
    (Context.work_for context ~timeout_ms:1e8);
  check "Script tree"
    (Tree.to_string (Context.tree context)
    = "Script(VariableDeclaration(let,VariableDefinition,Equals,Number))")

let test_can_parse_incrementally () =
  let source =
    [|
      "const {readFile} = require(\"fs\");";
      "readFile(\"package.json\", \"utf8\", (err, data) => {";
      "  console.log(data);";
      "});";
      "";
    |]
  in
  let doc =
    List.init 5_000 (fun i -> text source.(i mod Array.length source))
    |> S.Text.of_lines
  in
  let initial = State.create ~doc:(S.Change_set.Text doc) () in
  let length = S.Text.length doc in
  let time = ref 0. and offered = ref [] in
  let parser =
    parser_steps ~step:500 ~reuse:true
      ~on_start:(fun _ fragments -> offered := fragments)
      ~on_advance:(fun _ -> time := !time +. 4.)
      make_script
  in
  let context =
    Context.create
      ~clock_ms:(fun () -> !time)
      parser initial ~viewport:(range 0 length)
  in
  check "10 ms interrupts scripted incremental parse"
    (not (Context.work_for context ~timeout_ms:10.));
  check "cooperative interval is under 25 ms" (!time < 25.);
  check "resume completes" (Context.work_for context ~timeout_ms:1e8);
  let original = Context.tree context in
  check "original length" (Tree.length original = length);
  let tr =
    State.update initial [ S.Transaction.spec ~changes:(edit 0 5 "let") () ]
  in
  let next =
    Context.changes context
      (S.Change_set.desc (S.Transaction.changes tr))
      (S.Transaction.state tr)
  in
  check "mapped reusable fragment range"
    (match Context.fragments next with
    | [ f ] ->
        f.from = 3 && f.to_ = length - 2 && f.offset = 2 && f.tree == original
    | _ -> false);
  check "resuming after edit fits the short budget"
    (Context.work_for next ~timeout_ms:50.);
  check "edited parser received original tree without copying"
    (match !offered with [ f ] -> f.tree == original | _ -> false);
  let tree = Context.tree next in
  check "edited length" (Tree.length tree = length - 2);
  check "edited prefix"
    (String.starts_with ~prefix:"Script(VariableDeclaration(let,"
       (Tree.to_string tree))

let test_published_snapshot () =
  let data = Language.define_language_facet () in
  let root = top_with_data 1 "Root" data in
  let language =
    Language.create data (parser_steps ~step:200 (fun _ -> leaf root))
  in
  let state =
    state ~extensions:(Language.extension language) (String.make 5_000 'x')
  in
  let snapshot = Language.syntax_tree state in
  let context = Option.get (Language.parse_context state) in
  check "initial viewport prefix" (Tree.length snapshot = 3_000);
  check "incomplete tree" (not (Language.syntax_tree_available state));
  let later = Option.get (Language.ensure_syntax_tree state 3_700) in
  check "ensure restores old viewport" (Context.viewport context = range 0 3_000);
  check "ensure preserves the published snapshot"
    (Language.syntax_tree state == snapshot);
  check "ensure advances available syntax"
    (Language.syntax_tree_available ~upto:3_700 state);
  check "published partial fragment has an open end"
    (match Context.fragments context with f :: _ -> f.open_end | _ -> false);
  let later_state = apply state (S.Transaction.spec ()) in
  check "empty transaction publishes advanced syntax"
    (Language.syntax_tree later_state == later);
  check "old syntax remains unchanged" (Language.syntax_tree state == snapshot);
  let forced = ref later_state in
  check "forced parsing publishes its result as a transaction"
    (Language.force_parsing later_state 4_200 ~dispatch:(fun tr ->
         forced := apply !forced tr)
    && Tree.length (Language.syntax_tree !forced) = 4_200);
  let context =
    Context.create
      (parser_steps ~step:300 (fun _ -> leaf root))
      state ~viewport:(range 0 5_000)
  in
  check "one advance suspends"
    (not (Context.work context ~stop:(fun () -> true)));
  let next =
    Context.changes context (S.Change_set.desc (S.Change_set.empty 5_000)) state
  in
  check "the original context records pending work"
    (Context.tree_length context = 300);
  check "changes uses the committed tree from before takeTree"
    (Context.tree next == Tree.empty && Context.fragments next = [])

let test_viewport_skips () =
  let doc = state (String.make 1_000 'x') in
  let context =
    Context.create
      (parser_direct (fun input -> leaf script (Input.length input)))
      doc ~viewport:(range 0 300)
  in
  check "complete parse" (Context.work context ~stop:(fun () -> false));
  Context.skip_until_in_view context (range 400 550);
  let old_fragments = Context.fragments context in
  check "touching the opening boundary keeps the skipped fragment"
    ((not (Context.update_viewport context (range 0 400)))
    && Context.fragments context == old_fragments);
  let tr =
    State.update doc [ S.Transaction.spec ~changes:(edit 400 400 "abc") () ]
  in
  let next =
    Context.changes context
      (S.Change_set.desc (S.Transaction.changes tr))
      (S.Transaction.state tr)
  in
  check "viewport end follows the right side of insertion"
    (Context.viewport next = range 0 403);
  check "skipped start follows the right side of insertion"
    (not (Context.update_viewport next (range 401 403)));
  check "entering a previously skipped region resets parsing"
    (Context.update_viewport next (range 403 405))

let test_data_and_reconfiguration () =
  let key = Data.key () in
  let metadata value = Data.set key value Data.empty in
  let data = Language.define_language_facet ~base:(metadata "base") () in
  let top_A = top_with_data 1 "A" data and top_B = top_with_data 2 "B" data in
  let language top =
    Language.create data
      (parser_direct (fun input -> leaf top (Input.length input)))
  in
  let a = language top_A and b = language top_B in
  let compartment = S.Compartment.create () in
  let data_extension =
    S.Facet.of_ data (Data.set Data.word_chars (text "-") (metadata "override"))
  in
  let bundle = Language.Support.create ~support:data_extension a in
  let state =
    state "a-b"
      ~extensions:
        (S.Extension.group
           [
             S.Compartment.of_ compartment (Language.Support.extension bundle);
             Language.extension a;
           ])
  in
  check "language data orders the explicit facet before defaults"
    (State.language_data_at state key 1 = [ "override"; "base" ]);
  check "language data is visible to native editor word classification"
    (match State.word_at state 1 with
    | Some word -> S.Selection_range.to_ word = 3
    | None -> false);
  check "both language values share the top node data facet"
    (Language.is_active_at a state 1 && Language.is_active_at b state 1);
  let next =
    apply state
      (S.Transaction.spec
         ~effects:
           [ S.Compartment.reconfigure compartment (Language.extension b) ]
         ())
  in
  check "first-wins language reconfiguration resets the tree"
    (Tree.to_string (Language.syntax_tree next) = "B");
  check "separate language providers each contribute the active data"
    (State.language_data_at next key 1 = [ "base"; "base" ]);
  let none =
    apply next
      (S.Transaction.spec
         ~effects:
           [ S.State_effect.of_ S.State_effect.reconfigure S.Extension.empty ]
         ())
  in
  check "removing a language clears state and availability"
    (Language.syntax_tree none == Tree.empty
    && not (Language.syntax_tree_available none))

let test_mounted_language_data () =
  let key = Data.key () in
  let metadata value = Data.set key value Data.empty in
  let outer = Language.define_language_facet ~base:(metadata "root") () in
  let inner = Language.define_language_facet ~base:(metadata "nested") () in
  let sub1 = Language.define_language_facet ~base:(metadata "extend") () in
  let sub2 = Language.define_language_facet () in
  let resolved = ref [] in
  let rule kind test facet = { Language.kind; test; facet } in
  let rules =
    [
      rule Language.Replace (fun _ editor -> State.read_only editor) sub2;
      rule Language.Extend
        (fun node _ ->
          resolved := Tree.Syntax_node.name node :: !resolved;
          true)
        sub1;
    ]
  in
  let inner_type =
    top_with_data 2 "Nested" inner
      ~props:
        [ Node_type.Binding (Node_prop.bind Language.sublanguage_prop rules) ]
  in
  let nested_tree =
    Tree.make inner_type
      [| (1, Tree.Node (leaf (node_type 3 "Token") 3)) |]
      ~length:14
  in
  let nested = Language.create inner (parser_direct (fun _ -> nested_tree)) in
  let outer_type = top_with_data 1 "Outer" outer in
  let host_type = node_type 4 "Host" in
  let parser =
    parser_direct (fun input ->
        let mount overlay bracketed =
          {
            Tree.tree = nested_tree;
            overlay;
            bracketed;
            parser = Parser.id (Language.parser nested);
          }
        in
        let host = leaf host_type 20 in
        Tree.make outer_type
          [|
            ( 10,
              Tree.Node
                (Tree.with_prop host Tree.mounted
                   (mount (Some [ range 2 7; range 11 16 ]) false)) );
            ( 32,
              Tree.Node
                (Tree.with_prop host Tree.mounted
                   (mount (Some [ range 2 16 ]) true)) );
            (55, Tree.Node (Tree.with_prop host Tree.mounted (mount None false)));
          |]
          ~length:(Input.length input))
  in
  let outer = Language.create outer parser in
  let state =
    state ~extensions:(Language.extension outer) (String.make 100 'x')
  in
  let query ?side index = State.language_data_at ?side state key index in
  check "nested metadata extends the base"
    (query 14 = [ "extend"; "nested" ] && !resolved = [ "Nested" ]);
  check "disjoint overlay ranges retain gaps"
    (query 19 = [ "root" ] && query 23 = [ "extend"; "nested" ]);
  check "overlay boundaries follow query bias"
    (query ~side:State.Language_data.Before 12 = [ "root" ]
    && query ~side:State.Language_data.After 12 = [ "extend"; "nested" ]
    && query ~side:State.Language_data.At 17 = [ "root" ]
    && query ~side:State.Language_data.Before 17 = [ "extend"; "nested" ]);
  check "bracketed overlays are entered at either boundary"
    (Language.is_active_at nested state 34
    && Language.is_active_at ~side:State.Language_data.After nested state 48);
  check "range queries return absolute overlays and replacement host extent"
    (Language.find_regions nested state
    = [ range 12 17; range 21 26; range 34 48; range 55 75 ]);
  check "active language covers the entire document"
    (Language.find_regions outer state = [ range 0 100 ]);
  let read_only =
    apply state
      (S.Transaction.spec
         ~effects:
           [
             S.State_effect.of_ S.State_effect.append_config
               (S.Facet.of_ State.read_only_facet true);
           ]
         ())
  in
  check "the first matching sublanguage replaces the base even when empty"
    (State.language_data_at read_only key 14 = [])

let test_worker () =
  let viewport = ref (range 0 3_600) and ready = ref false in
  let pending = ref [] in
  let waiting complete = pending := complete :: !pending in
  let skip = Context.skipping_parser ~until:waiting () in
  let data = Language.define_language_facet () in
  let ty = top_with_data 1 "Idle" data in
  let parser =
    parser_steps ~step:6_000 (fun input length ->
        if length >= 4_000 && not !ready then
          ignore (Parser.parse ~ranges:[ range 3_700 4_000 ] skip input);
        leaf ty length)
  in
  let lang = Language.create data parser in
  let editor =
    ref (state ~extensions:(Language.extension lang) (String.make 6_000 'x'))
  in
  let queue = Queue.create () and cancellations = ref 0 in
  let worker =
    Worker.create
      {
        state = (fun () -> !editor);
        viewport = (fun () -> !viewport);
        has_focus = (fun () -> true);
        now_ms = (fun () -> 0.);
        input_pending = None;
        schedule_idle =
          (fun ~min_pause_ms ~max_pause_ms callback ->
            check "idle bounds" (min_pause_ms = 100. && max_pause_ms = 500.);
            let canceled = ref false in
            Queue.add (fun () -> if not !canceled then callback None) queue;
            fun () ->
              canceled := true;
              incr cancellations);
        dispatch = (fun tr -> editor := apply !editor tr);
        report_error = (fun error -> raise error);
      }
  in
  check "worker scheduled" (Worker.is_running worker);
  Worker.update worker ~doc_changed:false ~selection_set:false;
  Queue.take queue ();
  check "first slice publishes viewport before parsing ahead"
    (Tree.length (Language.syntax_tree !editor) = 3_600);
  Queue.take queue ();
  check "skip is incomplete despite a full-length tree"
    (Tree.length (Language.syntax_tree !editor) = 6_000
    && (not (Language.syntax_tree_available !editor))
    && Worker.is_running worker);
  ready := true;
  List.iter (fun finish -> finish (Ok ())) !pending;
  Queue.take queue ();
  check "ready nested parser publishes completed syntax"
    (Language.syntax_tree_available !editor && not (Worker.is_running worker));
  let next_lang = Language.create data parser in
  editor :=
    apply !editor
      (S.Transaction.spec
         ~effects:
           [
             S.State_effect.of_ S.State_effect.reconfigure
               (Language.extension next_lang);
           ]
         ());
  Worker.update worker ~doc_changed:false ~selection_set:false;
  check "new language schedules parse work" (Worker.is_running worker);
  Worker.destroy worker;
  Queue.take queue ();
  check "destroying worker cancels the outstanding idle callback"
    ((not (Worker.is_running worker))
    && !cancellations = 1
    && Tree.length (Language.syntax_tree !editor) = 3_000)

let test_indent_on_input () =
  let rules =
    Data.set Indent.indent_on_input_rule
      (fun prefix -> S.Utf16.equal prefix (text "    }"))
      Data.empty
  in
  let data = Language.define_language_facet ~base:rules () in
  let root =
    top_with_data 1 "Document" data
      ~props:
        [
          Node_type.Binding
            (Node_prop.bind Indent.indent_node_prop (fun context ->
                 Some
                   (if Indent.Tree_indent_context.pos context = 0 then 2 else 0)));
        ]
  in
  let language =
    Language.create data
      (parser_direct (fun input -> leaf root (Input.length input)))
  in
  let initial =
    state "    \n      }"
      ~extensions:
        (S.Extension.group
           [
             Language.extension language;
             Indent.indent_on_input ();
             S.Facet.of_ State.allow_multiple_selections true;
           ])
  in
  check "indentation reads the active language tree"
    (Indent.get_indentation_at initial 0 = Some 2);
  let selection =
    S.Editor_selection.create
      [ S.Selection_range.cursor 5; S.Selection_range.cursor 13 ]
  in
  let input user_event inserted =
    apply initial
      (S.Transaction.spec ~user_event ~selection ~changes:(edit 4 4 inserted) ())
  in
  let check_doc expected state =
    S.Utf16.equal (S.Text.to_string (State.doc state)) (text expected)
  in
  let typed = input "input.type" "}" in
  check "matching typing adjusts both selected lines and maps the selections"
    (check_doc "  }\n}" typed
    && List.map S.Selection_range.head
         (S.Editor_selection.ranges (State.selection typed))
       = [ 3; 5 ]);
  check "matching completion uses the same filter"
    (check_doc "  }\n}" (input "input.complete" "}"));
  check "nonmatching typing and other input events preserve the original edits"
    (check_doc "    x\n      }" (input "input.type" "x")
    && check_doc "    }\n      }" (input "input.paste" "}"))

let test_lr_parser_adapter () =
  let module Lr = Lezer_lr.Parse in
  let module Lr_language = Language.Lr_language in
  (* The @lezer/generator named-tops fixture, also in the LR generator suite. *)
  let spec =
    Lr.spec ~version:14
      ~states:
        (Encoded "zOQOPOOOQOPOOOOOO'#C_'#C_OOOO'#C^'#C^OVOPOOOOOO'#C`'#C`QOOOOO")
      ~state_data:(Encoded "[~OVQO~OWTO~O")
      ~goto:(Encoded "bTPPUX_RSOQRORSPRUS") ~node_names:"⚠ X FOO B C Y"
      ~max_term:8 ~repeat_node_count:0
      ~token_data:(Encoded "c~RQ#U#VX#V#W^~^OV~~cOW~") ~tokenizers:[ Group 0 ]
      ~top_rules:[ ("X", (0, 1)); ("Y", (1, 5)) ]
      ~token_prec:0 ~skipped_nodes:[ 0 ] ()
  in
  let parser = Result.fold ~ok:Fun.id ~error:failwith (Lr.deserialize spec) in
  let key = Data.key () in
  let original =
    Lr_language.define ~name:"fixture"
      ~language_data:(Data.set key true Data.empty)
      parser
  in
  let configured =
    Lr_language.configure ~name:"" ~top:"Y"
      ~wrap:(fun parse _ _ _ -> parse)
      original
  in
  let token = Node_set.get (Lr.node_set (Lr_language.parser original)) 4 in
  let before = Lr_language.language original
  and after = Lr_language.language configured in
  let editor = state "bc" ~extensions:(Language.extension after) in
  check
    "LR adapter keeps metadata and language name across parser configuration"
    (before != after
    && Language.data before == Language.data after
    && Language.name after = "fixture"
    && (not (Language.allows_nesting before))
    && Language.allows_nesting after
    && Node_type.prop token Language.language_data_prop = None
    && State.language_data_at editor key 0 = [ true ]);
  check "LR adapter parses with the new top rule"
    (Tree.to_string (Language.syntax_tree editor) = "Y(B,C)")

let adapted_upstream_cases =
  [ (19, test_can_parse_a_document); (25, test_can_parse_incrementally) ]

let () =
  List.iter (fun (_, run) -> run ()) adapted_upstream_cases;
  test_published_snapshot ();
  test_viewport_skips ();
  test_data_and_reconfiguration ();
  test_mounted_language_data ();
  test_worker ();
  test_indent_on_input ();
  test_lr_parser_adapter ();
  print_endline "language state: 9 cases passed"
