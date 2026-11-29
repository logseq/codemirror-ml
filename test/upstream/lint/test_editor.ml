(* SPDX-License-Identifier: MIT
   Copyright (C) 2018-2021 by Marijn Haverbeke and others.
   Ports test/test-lint.ts at f71583124fa13052d0ac1c5ead5813448a429353. *)
module Lint = Codemirror_ml_lint.Lint
module Editor = Lint.Editor
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module EV = View.Editor_view
open State

let check label condition = if not condition then failwith label

let diagnostic ?actions severity from to_ message : Editor.diagnostic =
  match Lint.create ?actions ~severity ~message Lint.{ from; to_ } with
  | Ok report -> report
  | Error _ -> failwith "Invalid fixture diagnostic"

let w from to_ message = diagnostic Lint.Warning from to_ message
let e from to_ message = diagnostic Lint.Error from to_ message

let transaction state spec =
  Transaction.state (Editor_state.update state [ spec ])

let state ?(doc = "0123456789") reports =
  let state =
    Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 doc)) ()
  in
  transaction state (Lint.set_diagnostics state reports)

let edit from to_ text =
  Transaction.spec
    ~changes:
      (Change_set.Edit
         {
           from;
           to_ = Some to_;
           insert = Some (Change_set.String (Utf16.of_utf8 text));
         })
    ()

let snapshot state =
  let result = ref [] in
  Lint.for_each_diagnostic state (fun diagnostic from to_ ->
      result :=
        (from, to_, Lint.severity_name diagnostic.severity, diagnostic.message)
        :: !result);
  List.rev !result

let check_reports label state reports =
  check label
    (snapshot state
    = List.map
        (fun (d : Editor.diagnostic) ->
          ( d.original.from,
            d.original.to_,
            Lint.severity_name d.severity,
            d.message ))
        reports)

let content_decorations state =
  match Editor_state.facet state EV.decorations with
  | EV.Static decoration :: _ -> decoration
  | _ -> failwith "Expected state-provided lint decorations"

let decoration_snapshot state convert =
  let result = ref [] in
  Range_set.between
    (View.Decoration.indexed_ranges (content_decorations state))
    ~from:0 ~to_:10
    (fun from to_ value ->
      result := (from, to_, convert (Range_value.payload value)) :: !result;
      true);
  List.rev !result

let upstream_cases =
  [
    ( "can store diagnostics",
      fun () ->
        let reports = [ w 0 1 "warning"; e 3 4 "error" ] in
        check_reports "stored" (state reports) reports );
    ( "can map diagnostics through changes",
      fun () ->
        let state =
          state [ e 0 2 "before"; w 3 4 "warning"; e 5 7 "after" ]
          |> fun state -> transaction state (edit 2 5 "")
        in
        check_reports "mapped" state [ e 0 2 "before"; e 2 4 "after" ] );
    ( "doesn't include new text in diagnostics",
      fun () ->
        let state =
          state [ e 0 2 "before"; e 2 4 "after" ] |> fun state ->
          transaction state (edit 2 2 "x")
        in
        check_reports "boundaries" state [ e 0 2 "before"; e 3 5 "after" ] );
    ( "properly stores overlapping diagnostics",
      fun () ->
        let reports = [ e 3 4 "c"; w 0 5 "a"; e 0 5 "b"; w 4 8 "d" ] in
        check_reports "overlap" (state reports) reports );
    ( "properly stores empty diagnostics",
      fun () ->
        let reports = [ e 2 2 "b"; e 2 2 "c"; w 0 5 "a"; w 5 5 "d" ] in
        check_reports "empty" (state reports) reports );
    ( "doesn't create overlapping decorations",
      fun () ->
        let state = state [ w 0 5 "a"; e 0 5 "b"; e 3 4 "c"; w 4 8 "d" ] in
        let class_name decoration =
          List.assoc "class" (View.Decoration.attributes decoration)
        in
        check "segmented decorations"
          (decoration_snapshot state class_name
          = [
              (0, 3, "cm-lintRange cm-lintRange-error");
              (3, 4, "cm-lintRange cm-lintRange-error");
              (4, 5, "cm-lintRange cm-lintRange-error");
              (5, 8, "cm-lintRange cm-lintRange-warning");
            ]) );
    ( "creates widgets for empty and newline-only ranges",
      fun () ->
        let state =
          state ~doc:"a\nb\n\ncd" [ w 0 0 "a"; e 1 2 "b"; e 3 5 "c"; w 6 6 "d" ]
        in
        check "point widgets"
          (decoration_snapshot state (fun decoration ->
               Option.is_some (View.Decoration.widget_of decoration))
          = [ (0, 0, true); (1, 1, true); (3, 3, true); (6, 6, true) ]) );
  ]

type node = {
  tag : View.Overlay.tag;
  mutable text : Utf16.t;
  mutable attrs : View.View_attributes.t;
  mutable handlers : View.Overlay.handlers option;
  mutable children : node list;
  mutable focused : bool;
  mutable parent : node option;
}

let node tag =
  {
    tag;
    text = Utf16.empty;
    attrs = [];
    handlers = None;
    children = [];
    focused = false;
    parent = None;
  }

let rec remove target = function
  | [] -> []
  | item :: rest -> if item == target then rest else item :: remove target rest

let detach child =
  Option.iter
    (fun parent -> parent.children <- remove child parent.children)
    child.parent;
  child.parent <- None

type timer = { at : float; mutable cancelled : bool; callback : unit -> unit }

type host = {
  mutable now : float;
  mutable timers : timer list;
  mutable deferred : (unit -> unit) list;
  mutable surfaces : View.Overlay.t list;
  root : node;
  mutable errors : string list;
  mutable editor_focused : bool;
}

let make_host () =
  let host =
    {
      now = 0.;
      timers = [];
      deferred = [];
      surfaces = [];
      root = node (View.Overlay.Element "root");
      errors = [];
      editor_focused = false;
    }
  in
  let ops : node View.Overlay.Retained.ops =
    {
      create = node;
      text = (fun node text -> node.text <- text);
      attributes = (fun node ~previous:_ attrs -> node.attrs <- attrs);
      handlers =
        (fun node handlers ->
          node.handlers <- Some handlers;
          fun () -> node.handlers <- None);
      insert =
        (fun ~parent ~before child ->
          detach child;
          let rec insert = function
            | [] -> [ child ]
            | item :: rest as all ->
                if
                  Option.fold ~none:false
                    ~some:(fun before -> item == before)
                    before
                then child :: all
                else item :: insert rest
          in
          parent.children <- insert parent.children;
          child.parent <- Some parent);
      detach;
      release = (fun _ -> ());
      focus = (fun node -> node.focused <- true);
      reveal = (fun _ -> ());
    }
  in
  let retained = View.Overlay.Retained.create ops host.root in
  let view_host =
    {
      View.View_host.inert with
      now_ms = (fun () -> host.now);
      set_timeout =
        (fun ~delay_ms callback ->
          let timer =
            { at = host.now +. delay_ms; cancelled = false; callback }
          in
          host.timers <- timer :: host.timers;
          fun () -> timer.cancelled <- true);
      defer = (fun callback -> host.deferred <- callback :: host.deferred);
      focus = (fun () -> host.editor_focused <- true);
      render_overlays =
        (fun overlays ->
          host.surfaces <- overlays;
          ignore
            (View.Overlay.Retained.update retained
               (List.map (fun overlay -> overlay.View.Overlay.content) overlays));
          true);
    }
  in
  (host, view_host)

let rec flush host =
  match List.rev host.deferred with
  | [] -> ()
  | callbacks ->
      host.deferred <- [];
      List.iter (fun callback -> callback ()) callbacks;
      flush host

let advance host to_ =
  let rec run () =
    flush host;
    let timers =
      List.filter
        (fun timer -> (not timer.cancelled) && timer.at <= to_)
        host.timers
      |> List.sort (fun a b -> Float.compare a.at b.at)
    in
    match timers with
    | [] ->
        host.now <- to_;
        flush host
    | timer :: _ ->
        host.now <- timer.at;
        timer.cancelled <- true;
        timer.callback ();
        run ()
  in
  run ()

let create_view ?(extensions = Extension.empty) ?(doc = "0123456789") () =
  let host, view_host = make_host () in
  let view =
    EV.create ~host:view_host
      ~doc:(Change_set.String (Utf16.of_utf8 doc))
      ~extensions
      ~report_exception:(fun context exn ->
        host.errors <- (context ^ Printexc.to_string exn) :: host.errors)
      ()
  in
  (host, view)

let dispatch view spec =
  match EV.dispatch_specs view [ spec ] with
  | Ok () -> ()
  | Error _ -> failwith "Dispatch failed"

let publish view reports =
  dispatch view (Lint.set_diagnostics (EV.state view) reports)

let rec find_node predicate root =
  if predicate root then Some root
  else List.find_map (find_node predicate) root.children

let has_attr name value node = List.assoc_opt name node.attrs = Some value

let get_node host predicate =
  match find_node predicate host.root with
  | Some node -> node
  | None -> failwith "Missing overlay node"

let key name =
  View.Keymap.
    {
      key = key_of_name name;
      modifiers = no_modifiers;
      base_key = None;
      shifted_key = None;
      is_modifier = false;
    }

let presentation () =
  let actions = ref [] in
  let action : EV.t Lint.action =
    {
      name = "Fix";
      button_class = Some "fix";
      apply = (fun _ range -> actions := range :: !actions);
    }
  in
  let report = diagnostic ~actions:[ action ] Lint.Warning 2 4 "repair" in
  let host, view =
    create_view ~doc:"abcde\nnext" ~extensions:(Editor.lint_gutter ()) ()
  in
  publish view [ report; e 6 7 "second" ];
  check "gutter grouped"
    (List.map
       (fun (marker : Editor.gutter_marker) -> marker.pos)
       (Editor.gutter_markers (EV.state view))
    = [ 0; 6 ]);
  check "open panel" (Lint.open_lint_panel view);
  let list = get_node host (has_attr "role" "listbox") in
  check "panel focused" list.focused;
  let button = get_node host (has_attr "class" "cm-diagnosticAction fix") in
  dispatch view (edit 0 0 "x");
  let run =
    match button.handlers with
    | Some { mouse_down = Some run; _ } -> run
    | _ -> failwith "Missing action handler"
  in
  ignore (run ());
  (match !actions with
  | [ range ] -> check "mapped action" (range.from = 3 && range.to_ = 5)
  | _ -> failwith "Action not invoked");
  dispatch view (Transaction.spec ());
  let button = get_node host (has_attr "class" "cm-diagnosticAction fix") in
  let click =
    match button.handlers with
    | Some { click = Some run; _ } -> run
    | _ -> failwith "Missing click handler"
  in
  ignore (click ());
  check "mousedown and click apply only once" (List.length !actions = 1);
  check "move panel" (Editor.panel_keydown view (key "ArrowDown"));
  let selected =
    Option.get
      (Editor.selected (Editor_state.field (EV.state view) Editor.lint_state))
  in
  check "selected diagnostic" (selected.current.from = 7);
  check "panel action mnemonic" (Editor.panel_keydown view (key "Home"));
  check "mnemonic" (Editor.panel_keydown view (key "f"));
  check "action mnemonic applied" (List.length !actions = 2);
  check "boundary exclusion"
    (Option.is_none (Editor.tooltip_at view ~pos:3 ~side:(-1)));
  check "boundary inclusion"
    (Option.is_some (Editor.tooltip_at view ~pos:3 ~side:1));
  check "hover" (Editor.show_hover view ~pos:4 ~side:1);
  check "tooltip rendered"
    (List.exists
       (fun overlay -> overlay.View.Overlay.key = "lint-tooltip")
       host.surfaces);
  dispatch view (edit 3 3 "x");
  check "hover hides on line edit"
    (not
       (List.exists
          (fun overlay -> overlay.View.Overlay.key = "lint-tooltip")
          host.surfaces));
  let marker = get_node host (has_attr "id" "cm-lint-gutter-0") in
  let enter, move =
    match marker.handlers with
    | Some { mouse_enter = Some enter; mouse_move = Some move; _ } ->
        (enter, move)
    | _ -> failwith "Missing gutter hover handlers"
  in
  enter ();
  advance host 200.;
  move ();
  advance host 499.;
  check "gutter hover waits after movement"
    (not
       (List.exists
          (fun overlay -> overlay.View.Overlay.key = "lint-tooltip")
          host.surfaces));
  advance host 500.;
  check "gutter anchors marker"
    (List.exists
       (fun overlay -> overlay.View.Overlay.anchor_id = Some "cm-lint-gutter-0")
       host.surfaces);
  Editor.hide_hover view;
  check "next diagnostic" (Lint.next_diagnostic view);
  check "navigation hover"
    (List.exists
       (fun overlay -> overlay.View.Overlay.key = "lint-tooltip")
       host.surfaces);
  check "previous diagnostic" (Lint.previous_diagnostic view);
  check "panel escape" (Editor.panel_keydown view (key "Escape"));
  check "editor focused" host.editor_focused;
  check "panel closed" (not (Lint.close_lint_panel view));
  check "no host errors" (host.errors = []);
  ignore (EV.destroy view)

let scheduling () =
  let pending = ref [] and cancellations = ref 0 in
  let source _ settle =
    pending := settle :: !pending;
    fun () -> incr cancellations
  in
  let config = Editor.config ~delay:50. ~auto_panel:true () in
  let host, view =
    create_view ~extensions:(Lint.linter ~config (Some source)) ()
  in
  advance host 49.;
  check "debounced startup" (!pending = []);
  advance host 50.;
  check "initial source" (List.length !pending = 1);
  let stale = List.hd !pending in
  dispatch view (edit 0 0 "x");
  check "cancel superseded" (!cancellations = 1);
  stale (Ok [ w 0 1 "stale" ]);
  flush host;
  check "stale rejected" (Lint.state_diagnostic_count (EV.state view) = 0);
  advance host 100.;
  let settle = List.hd !pending in
  settle (Ok [ w 1 2 "current" ]);
  flush host;
  check "current published" (Lint.state_diagnostic_count (EV.state view) = 1);
  check "automatic panel"
    (Editor.panel_open (Editor_state.field (EV.state view) Editor.lint_state));
  dispatch view (edit 0 0 "y");
  Lint.force_linting view;
  check "force runs pending" (List.length !pending = 3);
  let forced = List.hd !pending in
  forced (Ok []);
  flush host;
  check "empty closes auto panel"
    (not
       (Editor.panel_open
          (Editor_state.field (EV.state view) Editor.lint_state)));
  dispatch view (edit 0 0 "z");
  Lint.force_linting view;
  let late = List.hd !pending in
  ignore (EV.destroy view);
  late (Ok [ w 0 1 "destroyed" ]);
  advance host 1000.;
  check "destroy cancels" (!cancellations >= 2);
  check "no scheduler errors" (host.errors = []);
  let host, view =
    create_view
      ~extensions:
        (Extension.group
           [
             Lint.linter
               ~config:(Editor.config ~delay:0. ())
               (Some (Editor.synchronous (fun _ -> [ w 0 1 "first" ])));
             Lint.linter
               ~config:(Editor.config ~delay:0. ())
               (Some
                  (fun source_view settle ->
                    let cancel =
                      EV.set_timeout source_view ~delay_ms:250. (fun () ->
                          settle (Ok [ e 2 3 "second" ]))
                    in
                    fun () -> cancel ()));
           ])
      ()
  in
  advance host 0.;
  advance host 200.;
  check "partial batch" (Lint.state_diagnostic_count (EV.state view) = 1);
  advance host 250.;
  check "completed batch" (Lint.state_diagnostic_count (EV.state view) = 2);
  ignore (EV.destroy view);
  let pending = ref [] in
  let source _ settle =
    pending := settle :: !pending;
    Fun.id
  in
  let compartment = Compartment.create () in
  let configured =
    Lint.linter ~config:(Editor.config ~delay:20. ()) (Some source)
  in
  let host, view =
    create_view ~extensions:(Compartment.of_ compartment configured) ()
  in
  advance host 20.;
  let stale_config = List.hd !pending in
  dispatch view
    (Transaction.spec
       ~effects:
         [
           Compartment.reconfigure compartment
             (Lint.linter
                ~config:
                  (Editor.config ~delay:30.
                     ~needs_refresh:View.View_update.selection_set ())
                (Some source));
         ]
       ());
  stale_config (Ok [ w 0 1 "old config" ]);
  flush host;
  check "config invalidates same-document results"
    (Lint.state_diagnostic_count (EV.state view) = 0);
  advance host 50.;
  check "config reschedules" (List.length !pending = 2);
  (List.hd !pending) (Ok [ w 0 1 "new config" ]);
  flush host;
  dispatch view (Transaction.spec ~selection:(Editor_selection.single 4) ());
  advance host 80.;
  check "refresh predicate schedules" (List.length !pending = 3);
  (List.hd !pending) (Error (Failure "expected source failure"));
  flush host;
  check "source failure reported" (List.length host.errors = 1);
  check "source failure preserves diagnostics"
    (Lint.state_diagnostic_count (EV.state view) = 1);
  ignore (EV.destroy view)

let run () =
  List.iter
    (fun (name, run) ->
      try run ()
      with exn ->
        failwith ("Editor lint " ^ name ^ ": " ^ Printexc.to_string exn))
    (upstream_cases
    @ [ ("presentation", presentation); ("scheduling", scheduling) ]);
  Printf.printf
    "Lint EditorState/View: 7 upstream + 2 presentation/scheduling contracts \
     passed\n"
