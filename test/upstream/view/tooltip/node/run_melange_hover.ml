module Test = Tooltip_cases
module View = Test.View
module State = Test.State
module E = Test.E
module T = View.Tooltip
module Core = View.View_host
module Host = T.Surface

type node = {
  contents : Host.content;
  mutable children : node list;
  mutable parent : node option;
  mutable placement : Host.placement option;
}

let node contents = { contents; children = []; parent = None; placement = None }
let box left top right bottom : Core.rect = { left; top; right; bottom }
let bounds = box 0. 0. 200. 120.

let fixture extensions =
  let key = Host.key () in
  let nest node = Host.pack key node
  and get node = Option.get (Host.unpack key node) in
  let root = node Host.Empty in
  let reads = ref 0 in
  let remove item =
    let item = get item in
    Option.iter
      (fun parent ->
        parent.children <-
          List.filter (fun child -> child != item) parent.children)
      item.parent;
    item.parent <- None
  in
  let rect item =
    incr reads;
    Some
      (match (get item).placement with
      | None -> box 0. 0. 50. 24.
      | Some p -> box p.left p.top (p.left +. 50.) (p.top +. 24.))
  in
  let surface : Host.t =
    {
      container = (fun _ -> nest root);
      release_container = ignore;
      create = (fun _ contents -> nest (node contents));
      remove;
      sync =
        (fun ~parent nodes ->
          let parent = get parent in
          parent.children <- List.map get nodes;
          List.iter (fun child -> child.parent <- Some parent) parent.children);
      contains =
        (fun parent child -> List.memq (get child) (get parent).children);
      position = (fun _ _ -> ());
      arrow = (fun _ _ -> ());
      geometry =
        (fun ~parent:_ ~position:_ ~first:_ ->
          incr reads;
          Some
            {
              visible = bounds;
              space = bounds;
              parent = bounds;
              scale = { x = 1.; y = 1. };
              fixed_left = 0.;
              fixed_supported = true;
            });
      rect;
      pointer_rect = rect;
      place =
        (fun item placement ->
          if Option.is_some placement && !reads < 2 then
            failwith "Placed tooltip before measuring";
          (get item).placement <- placement);
      watch = (fun _ ~resize:_ ~leave:_ () -> ());
    }
  in
  let time = ref 0. and timers = ref [] in
  let layout : Core.layout =
    {
      viewport = bounds;
      document_origin = { x = 10.; y = 10. };
      scale = { x = 1.; y = 1. };
      content_width = 200.;
      content_height = 20.;
      editor_size = { x = 200.; y = 120. };
      padding_top = 0.;
      padding_bottom = 0.;
      scroll_offset = 0.;
      scrolled_to_bottom = false;
      line_height = 18.;
      char_width = 10.;
      text_height = 14.;
      wrapping = false;
      direction = Left_to_right;
    }
  in
  let caret_rect ~assoc:_ pos =
    let x = 10. +. (10. *. float_of_int pos) in
    Some (box x 10. x 30.)
  in
  let host =
    {
      Core.inert with
      now_ms = (fun () -> !time);
      set_timeout =
        (fun ~delay_ms fn ->
          let active = ref (Some fn) in
          timers := (!time +. delay_ms, active) :: !timers;
          fun () -> active := None);
      tooltip_surface = Some surface;
      read_layout = (fun () -> Some layout);
      hit_test =
        (fun ~precise:_ (p : Core.point) ->
          Some
            {
              pos = max 0 (min 4 (int_of_float ((p.x -. 10.) /. 10.)));
              assoc = 1;
            });
      caret_rect;
    }
  in
  let doc = State.Utf16.of_utf8_result "test" |> Result.get_ok in
  let view = E.create ~host ~doc:(State.Change_set.String doc) ~extensions () in
  E.measure view;
  let move pos =
    let at : Core.point = { x = 11. +. (10. *. float_of_int pos); y = 11. } in
    ignore
      (E.handle_event view
         (View.View_event.create Host.move
            (Move { at; in_content = true; widget_pos = None })))
  in
  let later fn =
    time := !time +. 20.;
    let ready, waiting =
      List.partition (fun (deadline, _) -> deadline <= !time) !timers
    in
    timers := waiting;
    List.iter
      (fun (_, callback) -> Option.iter (fun call -> call ()) !callback)
      (List.rev ready);
    reads := 0;
    E.measure view;
    fn ()
  in
  let sections () =
    match root.children with
    | [ tip ] when Option.is_some tip.placement ->
        Some
          (List.map
             (fun section ->
               match section.contents with
               | Host.Text text -> State.Utf16.to_utf8 text
               | _ -> failwith "Expected tooltip section text")
             tip.children)
    | _ -> None
  in
  let destroy () =
    E.destroy view |> Result.get_ok;
    if root.children <> [] then failwith "Tooltip nodes leaked on destroy";
    if List.exists (fun (_, callback) -> Option.is_some !callback) !timers then
      failwith "Tooltip timers leaked on destroy"
  in
  ({ view; move; sections; later; destroy } : Test.fixture)

let lifecycle () =
  let cancel_count = ref 0 and mounted = ref 0 and destroyed = ref 0 in
  let complete = ref ignore in
  let create _ =
    let text = State.Utf16.of_utf8_result "retained" |> Result.get_ok in
    T.contents (Host.Text text)
      ~mount:(fun _ -> incr mounted)
      ~destroy:(fun () -> incr destroyed)
  in
  let hover =
    E.hover_tooltip ~hover_time:10. (fun _ _ _ ->
        T.Async
          (fun done_ ->
            complete := done_;
            fun () -> incr cancel_count))
  in
  let tip = T.make ~pos:0 create in
  let extensions =
    State.Extension.group
      [ E.hover_extension hover; State.Facet.of_ E.show_tooltip (Some tip) ]
  in
  let harness = fixture extensions in
  let view = harness.view in
  let retained = E.get_tooltip view tip in
  harness.move 0;
  harness.later (fun () ->
      let stale = !complete in
      harness.move 3;
      stale (Ok [ T.make ~pos:0 create ]);
      if !cancel_count <> 1 || E.has_hover_tooltips (E.state view) then
        failwith "Canceled lookup activated hover";
      E.dispatch_specs view [ State.Transaction.spec () ] |> Result.get_ok;
      if
        (not (Option.equal ( == ) retained (E.get_tooltip view tip)))
        || !mounted <> 1
      then failwith "Explicit tooltip did not retain its view";
      harness.later (fun () ->
          harness.destroy ();
          !complete (Ok [ T.make ~pos:3 create ]);
          if
            !destroyed <> 1 || !cancel_count <> 2
            || E.has_hover_tooltips (E.state view)
          then failwith "Tooltip lifetime survived view destruction"))

let () = Test.run fixture print_endline (fun () -> lifecycle ())
