(* Adapted from @codemirror/view 6.44.2, test/webtest-extension.ts and
   test/webtest-events.ts, at 139478818ccfd18b2625d3b6a7e5449087065225 (MIT). *)

module V = Codemirror_ml_view
module E = V.Editor_view
module H = V.View_host
module P = V.View_plugin
module U = V.View_update
module S = Codemirror_ml_state

let expect condition = if not condition then failwith "unexpected view result"

let ok = function
  | Ok () -> ()
  | Error _ -> failwith "expected a successful view update"

let string = S.Utf16.of_utf8
let dispatch view spec = ok (E.dispatch_specs view [ spec ])

let change from to_ text =
  S.Transaction.spec
    ~changes:
      (S.Change_set.Edit
         { from; to_ = Some to_; insert = Some (String (string text)) })
    ()

let with_effects effects = S.Transaction.spec ~effects ()

let create ?host ?(doc = "") extensions =
  E.create ?host ~doc:(S.Change_set.String (string doc)) ~extensions ()

type harness = {
  host : H.t;
  top : float ref;
  editor : V.View_attributes.t ref;
  content : V.View_attributes.t ref;
  tick : unit -> unit;
  drain : unit -> unit;
}

let harness () =
  let top = ref 0. in
  let editor = ref [] and content = ref [] in
  let pending = Queue.create () and deferred = Queue.create () in
  let drain_queue queue callback =
    let batch = Queue.create () in
    Queue.transfer queue batch;
    Queue.iter callback batch
  in
  let host =
    {
      H.inert with
      now_ms = (fun () -> 1.);
      defer = (fun callback -> Queue.add callback deferred);
      request_frame =
        (fun callback ->
          let pending_callback = ref (Some callback) in
          Queue.add pending_callback pending;
          fun () -> pending_callback := None);
      read_layout =
        (fun () ->
          Some
            {
              viewport = { left = 0.; right = 300.; top = 0.; bottom = 300. };
              document_origin = { x = 0.; y = -. !top };
              scale = { x = 1.; y = 1. };
              content_width = 300.;
              content_height = 7000.;
              editor_size = { x = 300.; y = 300. };
              padding_top = 0.;
              padding_bottom = 0.;
              scroll_offset = !top;
              scrolled_to_bottom = false;
              line_height = 14.;
              char_width = 7.;
              text_height = 14.;
              wrapping = false;
              direction = Left_to_right;
            });
      set_attributes =
        (fun ~editor:outer ~content:inner ->
          editor := outer;
          content := inner);
    }
  in
  {
    host;
    top;
    editor;
    content;
    tick =
      (fun () ->
        drain_queue pending (fun callback ->
            Option.iter (fun f -> f ()) !callback));
    drain = (fun () -> drain_queue deferred (fun f -> f ()));
  }

let case name f =
  try f () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let viewport_changes =
  ( "EditorView extension calls update when the viewport changes",
    fun () ->
      let harness = harness () in
      let seen = ref [] in
      let record view = seen := !seen @ [ E.viewport view ] in
      let plugin =
        E.Plugin.define
          ~spec:
            {
              P.default_spec with
              update =
                (fun () u -> if U.viewport_changed u then record (U.view u));
            }
          (fun view () -> record view)
      in
      let doc = String.concat "" (List.init 500 (fun _ -> "x\n")) in
      let view = create ~host:harness.host ~doc (E.Plugin.extension plugin) in
      expect (List.length !seen = 1);
      let first = List.hd !seen in
      expect (first.from = 0);
      harness.top := 2000.;
      E.measure view;
      expect (List.length !seen >= 2);
      let moved = List.nth !seen 1 in
      expect (moved.from > 0 && moved.to_ > first.from);
      harness.top := 4000.;
      let before = List.length !seen in
      E.measure view;
      expect (List.length !seen > before);
      ok (E.destroy view) )

let extension_cases =
  [
    ( "EditorView extension calls update on plugins",
      fun () ->
        let updates = ref 0 in
        let plugin =
          E.Plugin.define
            ~spec:
              {
                P.default_spec with
                update =
                  (fun prev u ->
                    expect (S.Editor_state.doc (U.start_state u) == !prev);
                    expect
                      (S.Editor_state.doc (U.state u)
                      == S.Editor_state.doc (E.state (U.view u)));
                    prev := S.Editor_state.doc (E.state (U.view u));
                    incr updates);
              }
            (fun view () -> ref (S.Editor_state.doc (E.state view)))
        in
        let view = create ~doc:"xyz" (E.Plugin.extension plugin) in
        expect (!updates = 0);
        dispatch view (change 1 2 "u");
        expect (!updates = 1);
        dispatch view
          (S.Transaction.spec ~selection:(S.Editor_selection.single 3) ());
        expect (!updates = 2);
        ok (E.destroy view) );
    ( "EditorView extension allows content attributes to be changed through \
       effects",
      fun () ->
        let harness = harness () in
        let extension =
          S.Facet.of_ E.content_attributes
            (Static_attributes [ ("spellcheck", "true") ])
        in
        let view = create ~host:harness.host extension in
        expect (List.assoc_opt "spellcheck" !(harness.content) = Some "true");
        ok (E.destroy view) );
    ( "EditorView extension allows editor attributes to be changed through \
       effects",
      fun () ->
        let harness = harness () in
        let extension =
          S.Facet.of_ E.editor_attributes
            (Static_attributes [ ("class", "something") ])
        in
        let view = create ~host:harness.host extension in
        let classes =
          List.assoc "class" !(harness.editor) |> String.split_on_char ' '
        in
        expect (List.mem "cm-editor" classes && List.mem "something" classes);
        ok (E.destroy view) );
    ( "EditorView extension redraws the view when phrases change",
      fun () ->
        let greeting = ref None in
        let plugin =
          E.Plugin.define
            ~spec:{ P.default_spec with destroy = (fun () -> greeting := None) }
            (fun view () ->
              greeting := Some (S.Editor_state.phrase (E.state view) "Hello"))
        in
        let lang = S.Compartment.create () in
        let view =
          create ~doc:"one"
            (S.Extension.group
               [
                 E.Plugin.extension plugin;
                 S.Compartment.of_ lang S.Extension.empty;
               ])
        in
        expect (!greeting = Some "Hello");
        dispatch view
          (with_effects
             [
               S.Compartment.reconfigure lang
                 (S.Facet.of_ S.Editor_state.phrases [ ("Hello", "Bonjour") ]);
             ]);
        expect (!greeting = Some "Bonjour");
        ok (E.destroy view) );
    ( "EditorView extension supports plugins with arguments",
      fun () ->
        let plugin = E.Plugin.define (fun _ arg -> arg) in
        let view = create (E.Plugin.of_ plugin 20) in
        expect (E.plugin view plugin = Some 20);
        ok (E.destroy view) );
  ]

let drawing_attributes =
  ( "EditorView drawing allows editor attributes to override each other",
    fun () ->
      let harness = harness () in
      let attribute value =
        S.Facet.of_ E.content_attributes
          (Static_attributes [ ("data-x", value) ])
      in
      let extensions =
        S.Extension.group
          [ attribute "x"; attribute "y"; S.Precedence.highest (attribute "z") ]
      in
      let view = create ~host:harness.host extensions in
      expect (List.assoc_opt "data-x" !(harness.content) = Some "z");
      ok (E.destroy view) )

let signal view name = ignore (E.handle_event view (V.View_event.plain name))

let with_handlers fn () =
  let log = ref [] in
  let push event tag =
    log :=
      (V.View_event.name event ^ if tag = "" then "" else "-" ^ tag) :: !log
  in
  let handler ?(result = false) tag _ event =
    push event tag;
    result
  in
  let handler_ext ?result event tag =
    E.event_handlers [ (event, handler ?result tag) ]
  in
  let observer_ext event tag =
    E.event_observers [ (event, fun _ event -> push event tag) ]
  in
  let with_view contributions run =
    let view = create (S.Extension.group contributions) in
    run view;
    ok (E.destroy view)
  in
  let trace expected = expect (String.concat " " (List.rev !log) = expected) in
  fn handler_ext observer_ext with_view trace

let event_cases =
  [
    ( "EditorView events runs built-in handlers",
      fun () ->
        let harness = harness () in
        let view = create ~host:harness.host S.Extension.empty in
        signal view "focus";
        expect (Option.value ~default:0. (E.last_focus_time view) > 0.);
        ok (E.destroy view) );
    ( "EditorView events runs custom handlers",
      with_handlers (fun handler _ with_view trace ->
          with_view
            [ handler ?result:None "focus" "" ]
            (fun view ->
              signal view "focus";
              trace "focus")) );
    ( "EditorView events runs handlers in the right order",
      with_handlers (fun handler _ with_view trace ->
          with_view
            [
              S.Extension.group
                [ handler ?result:None "x" "a"; handler ?result:None "y" "?" ];
              handler ?result:None "x" "b";
              S.Precedence.high (handler ?result:None "x" "c");
            ]
            (fun view ->
              signal view "x";
              trace "x-c x-a x-b")) );
    ( "EditorView events stops running handlers on handled events",
      with_handlers (fun handler _ with_view trace ->
          with_view
            [ handler ~result:true "x" "a"; handler ?result:None "x" "b" ]
            (fun view ->
              signal view "x";
              trace "x-a")) );
    ( "EditorView events runs observers before handlers",
      with_handlers (fun handler observer with_view trace ->
          with_view
            [ handler ?result:None "x" "a"; observer "x" "b" ]
            (fun view ->
              signal view "x";
              trace "x-b x-a")) );
    ( "EditorView events can dynamically change event handlers",
      with_handlers (fun handler _ with_view trace ->
          let compartment = S.Compartment.create () in
          with_view
            [
              handler ?result:None "x" "a";
              S.Compartment.of_ compartment (handler ?result:None "x" "b");
            ]
            (fun view ->
              signal view "x";
              dispatch view
                (with_effects
                   [
                     S.Compartment.reconfigure compartment S.Extension.empty;
                     S.State_effect.of_ S.State_effect.append_config
                       (handler ?result:None "y" "c");
                   ]);
              signal view "x";
              signal view "y";
              signal view "z";
              trace "x-a x-b x-a y-c")) );
    ( "EditorView events runs handlers with this bound to the plugin",
      fun () ->
        let called = ref "" in
        let plugin =
          E.Plugin.define
            ~spec:
              {
                P.default_spec with
                event_handlers =
                  [
                    ( "x",
                      fun value _ _ ->
                        called := "yes " ^ value;
                        false );
                  ];
              }
            (fun _ () -> "!")
        in
        let view = create (E.Plugin.extension plugin) in
        signal view "x";
        expect (!called = "yes !");
        ok (E.destroy view) );
  ]

let supplemental () =
  case "transaction batches publish a composed update after a valid state chain"
    (fun () ->
      let notifications = ref [] in
      let view =
        create ~doc:"abcd"
          (S.Facet.of_ E.update_listener (fun u ->
               notifications := u :: !notifications))
      in
      let original = E.state view in
      let first = S.Editor_state.update original [ change 1 2 "XY" ] in
      let second =
        S.Editor_state.update (S.Transaction.state first) [ change 3 4 "Z" ]
      in
      expect
        (E.update view [ first; first ] = Error (E.Transaction_start_mismatch 1));
      expect (E.state view == original && !notifications = []);
      ok (E.dispatch_transactions view [ first; second ]);
      let update = List.hd !notifications in
      expect (U.start_state update == original);
      expect (U.state update == S.Transaction.state second);
      expect
        (U.doc_changed update && U.geometry_changed update
        && not (U.selection_set update));
      expect
        (S.Text.equal
           (S.Change_set.apply (U.changes update) (S.Editor_state.doc original))
           (S.Editor_state.doc (E.state view)));
      ok (E.destroy view));
  case "measurement replaces keyed work and separates reads and writes"
    (fun () ->
      let harness = harness () in
      let view = create ~host:harness.host S.Extension.empty in
      harness.tick ();
      let log = ref [] in
      let push entry = log := entry :: !log in
      let key = V.Measure.key () in
      let old = V.Measure.request ~key (fun _ -> push "obsolete") in
      let string_request =
        V.Measure.request
          ~write:(fun value _ -> push value)
          (fun _ ->
            push "read second";
            "write second")
      in
      let replacement =
        V.Measure.request ~key
          ~write:(fun number _ -> push (string_of_int number))
          (fun view ->
            expect (E.update view [] = Error E.Update_in_progress);
            push "read first";
            7)
      in
      E.request_measure ~request:old view;
      E.request_measure ~request:string_request view;
      E.request_measure ~request:replacement view;
      E.request_measure ~request:string_request view;
      harness.tick ();
      expect
        (List.rev !log = [ "read first"; "read second"; "7"; "write second" ]);
      E.request_measure ~request:old view;
      ok (E.destroy view);
      harness.tick ();
      expect (List.length !log = 4));
  case "plugin lookup forces a pending dependency update and isolates failure"
    (fun () ->
      let reports = ref 0 and destroyed = ref 0 and seen = ref [] in
      let dependent =
        E.Plugin.define
          ~spec:
            {
              P.default_spec with
              update =
                (fun count _ ->
                  incr count;
                  failwith "crash");
              destroy = (fun _ -> incr destroyed);
            }
          (fun _ () -> ref 0)
      in
      let first =
        E.Plugin.define
          ~spec:
            {
              P.default_spec with
              update =
                (fun () u -> seen := E.plugin (U.view u) dependent :: !seen);
            }
          (fun _ () -> ())
      in
      let view =
        create
          (S.Extension.group
             [
               E.Plugin.extension first;
               E.Plugin.extension dependent;
               S.Facet.of_ E.exception_sink (fun _ -> incr reports);
             ])
      in
      expect (Option.is_some (E.plugin view dependent));
      dispatch view (change 0 0 "x");
      expect (!seen = [ None ] && !destroyed = 1 && !reports = 1);
      ok (E.destroy view);
      expect (!destroyed = 1))

let () =
  List.iter
    (fun (name, run) -> case name run)
    ((viewport_changes :: extension_cases) @ (drawing_attributes :: event_cases));
  supplemental ();
  print_endline "Editor view lifecycle: 17 cases"
