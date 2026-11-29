(* Adapted from @codemirror/view 6.44.2, src/editorview.ts and
   src/extension.ts, at 139478818ccfd18b2625d3b6a7e5449087065225 (MIT). *)

module State = Codemirror_ml_state
module Editor_state = State.Editor_state
module Edit = State.Transaction
module Change = State.Change_set
module Facet = State.Facet
module Range = State.Selection_range
module Selection = State.Editor_selection

type phase = Idle | Reading | Updating
type tab_mode = Disabled | Enabled | Until of float

type cached_order = {
  from : int;
  to_ : int;
  direction : Bidi.direction;
  isolates : Bidi.isolate list;
  spans : Bidi.span array;
}

type update_error = Update_in_progress | Transaction_start_mismatch of int
type 'view input_update = Published of 'view View_update.t | Reset
type input_result = Applied | Handled | Unchanged | Restore

type t = {
  host : View_host.t;
  report_exception : string -> exn -> unit;
  dispatch_override : (Edit.t list -> t -> (unit, update_error) result) option;
  plugins : t View_plugin.registry;
  measurements : t Measure.queue;
  mutable state : Editor_state.t;
  mutable layout : View_layout.t;
  mutable layout_decorations : Decoration.set list;
  mutable bidi_cache : cached_order list;
  mutable phase : phase;
  mutable destroyed : bool;
  mutable cancel_frame : (unit -> unit) option;
  mutable measuring : bool;
  mutable notifies_focus : bool;
  mutable last_focus_time : float option;
  mutable composing : bool;
  mutable input : Input.t;
  mutable pointer : Pointer.t;
  mutable selection_origin : (Domchange.selection_origin * float) option;
  keyboard_id : Keymap.editor_id;
  mutable input_update : t input_update -> unit;
  mutable tab_mode : tab_mode;
  mutable scroll_target : Scroll_target.t option;
  mutable attributes : (View_attributes.t * View_attributes.t) option;
  mutable event_names : string list;
}

type view = t
type update = t View_update.t

type attributes =
  | Static_attributes of View_attributes.t
  | Dynamic_attributes of (t -> View_attributes.t)

type decoration_source =
  | Static of Decoration.set
  | Dynamic of (t -> Decoration.set)

type block_wrapper_source =
  | Static_wrappers of Tile.Block_wrapper.set
  | Dynamic_wrappers of (t -> Tile.Block_wrapper.set)

let state t = t.state
let destroyed t = t.destroyed
let viewport t = View_layout.viewport t.layout
let visible_ranges t = View_layout.visible_ranges t.layout
let render_ranges t = View_layout.render_ranges t.layout
let in_view t = View_layout.in_view t.layout
let has_focus t = (not t.destroyed) && t.host.has_focus ()
let last_focus_time t = t.last_focus_time
let composing t = t.composing
let set_composing t composing = t.composing <- composing
let input_started t = Input.started t.input
let input_ready t = (not t.destroyed) && t.phase = Idle
let observe_input_updates t notify = t.input_update <- notify
let scroll_target t = t.scroll_target

let take_scroll_target t =
  let target = t.scroll_target in
  t.scroll_target <- None;
  View_layout.clear_scroll_target t.layout;
  target

let update_listener : (update -> unit, _) Facet.t = Facet.define_list ()

let input_handler :
    ( t -> Domchange.edit -> default:(unit -> Edit.t) -> bool,
      (t -> Domchange.edit -> default:(unit -> Edit.t) -> bool) list )
    Facet.t =
  Facet.define_list ()

let exception_sink : (exn -> unit, _) Facet.t = Facet.define_list ()

let focus_change_effect :
    (Editor_state.t -> bool -> State.State_effect.t option, _) Facet.t =
  Facet.define_list ()

let editor_attributes : (attributes, _) Facet.t = Facet.define_list ()
let content_attributes : (attributes, _) Facet.t = Facet.define_list ()
let decorations : (decoration_source, _) Facet.t = Facet.define_list ()
let outer_decorations : (decoration_source, _) Facet.t = Facet.define_list ()
let block_wrappers : (block_wrapper_source, _) Facet.t = Facet.define_list ()
let bidi_isolated_ranges : (decoration_source, _) Facet.t = Facet.define_list ()

let per_line_text_direction : (bool, bool) Facet.t =
  Facet.define ~combine:(List.exists Fun.id) ()

type atomic_ranges = Cursor.atomic_ranges =
  | Atomic_ranges : 'a State.Range_set.t -> atomic_ranges

let atomic_ranges : (t -> atomic_ranges, _) Facet.t = Facet.define_list ()

let scroll_handler : (t -> Scroll_target.t -> bool, _) Facet.t =
  Facet.define_list ()

let scroll_into_view = Scroll_target.scroll_into_view

let editable =
  Facet.define ~combine:(function enabled :: _ -> enabled | [] -> true) ()

let cursor_scroll_margin =
  Facet.define ~compare:( = )
    ~combine:(function
      | margin :: _ -> margin | [] -> View_host.{ x = 5.; y = 5. })
    ()

let line_wrapping =
  Facet.of_ content_attributes
    (Static_attributes [ ("class", "cm-lineWrapping") ])

let plugin_sources : (t View_plugin.source, _) Facet.t =
  Facet.define ~combine:View_plugin.unique ~compare:View_plugin.same_sources ()

let report t context exn =
  match Editor_state.facet t.state exception_sink with
  | [] -> t.report_exception context exn
  | sink :: _ -> sink exn

module Plugin = struct
  type ('arg, 'value) t = {
    raw : (view, 'arg, 'value) View_plugin.t;
    additional : State.Extension.t Lazy.t;
  }

  let define ?(spec = View_plugin.default_spec) ?decorations:provide_decorations
      ?provide make =
    let raw = View_plugin.define make spec in
    let rec plugin =
      {
        raw;
        additional =
          lazy
            (let from_value =
               Option.map
                 (fun get ->
                   Facet.of_ decorations
                     (Dynamic
                        (fun view ->
                          match
                            View_plugin.lookup view.plugins raw
                              ~report:(report view) view
                          with
                          | None -> Decoration.none
                          | Some value -> get value)))
                 provide_decorations
             in
             State.Extension.group
               (Option.to_list from_value
               @ Option.to_list
                   (Option.map (fun provide -> provide plugin) provide)));
      }
    in
    plugin

  let of_ plugin arg =
    State.Extension.group
      [
        Lazy.force plugin.additional;
        Facet.of_ plugin_sources (View_plugin.source plugin.raw arg);
      ]

  let extension plugin = of_ plugin ()
end

let plugin t plugin =
  View_plugin.lookup t.plugins plugin.Plugin.raw ~report:(report t) t

let event_handlers handlers =
  Plugin.extension
    (Plugin.define
       ~spec:
         {
           View_plugin.default_spec with
           event_handlers =
             List.map (fun (name, f) -> (name, fun () -> f)) handlers;
         }
       (fun _ () -> ()))

let event_observers observers =
  Plugin.extension
    (Plugin.define
       ~spec:
         {
           View_plugin.default_spec with
           event_observers =
             List.map (fun (name, f) -> (name, fun () -> f)) observers;
         }
       (fun _ () -> ()))

let configure_events t =
  let names =
    List.sort_uniq String.compare
      ("blur" :: "focus" :: "scroll" :: View_plugin.event_names t.plugins)
  in
  if t.event_names <> names then (
    t.host.set_event_names names;
    t.event_names <- names)

let main_selection state =
  State.Editor_selection.main (Editor_state.selection state)

let reset_input t =
  t.input <- Input.initial;
  t.pointer <- Pointer.initial;
  t.composing <- false;
  t.selection_origin <- None

let static_decoration_sources state = Editor_state.facet state decorations

let static_decorations sources =
  List.filter_map
    (function Static set -> Some set | Dynamic _ -> None)
    sources

let guesses_wrapping state =
  List.exists
    (function
      | Static_attributes attrs ->
          List.assoc_opt "class" attrs = Some "cm-lineWrapping"
      | Dynamic_attributes _ -> false)
    (Editor_state.facet state content_attributes)

let make_layout state decorations =
  View_layout.create ~wrapping:(guesses_wrapping state) ~decorations state

let resolve_decorations t sources =
  List.map
    (function
      | Static set -> set
      | Dynamic get -> (
          try get t
          with exn ->
            report t "decoration source" exn;
            Decoration.none))
    sources

let map_bidi_cache t changes =
  let desc = Change.desc changes in
  t.bidi_cache <-
    List.filter_map
      (fun entry ->
        if
          State.Change_desc.touches_range desc ~from:entry.from ~to_:entry.to_
            ()
          <> Untouched
        then None
        else
          Some
            {
              entry with
              from = State.Change_desc.map_pos desc ~assoc:1 entry.from;
              to_ = State.Change_desc.map_pos desc ~assoc:(-1) entry.to_;
            })
      t.bidi_cache

let render t ~changes =
  let sources = Editor_state.facet t.state decorations in
  let outer = Editor_state.facet t.state outer_decorations in
  let static = function Static _ -> true | Dynamic _ -> false in
  let allow_block =
    if List.for_all static sources && List.for_all static outer then None
    else
      let sources = List.map static sources in
      let authority =
        Array.of_list
          (if outer = [] then sources
           else sources @ [ List.for_all static outer ])
      in
      Some (fun rank -> rank >= Array.length authority || authority.(rank))
  in
  t.host.render
    {
      state = t.state;
      changes;
      viewport = viewport t;
      visible_ranges = visible_ranges t;
      render_ranges = render_ranges t;
      decorations = resolve_decorations t sources;
      outer_decorations = resolve_decorations t outer;
      line_gaps = View_layout.line_gap_decorations t.layout;
      block_wrappers =
        Editor_state.facet t.state block_wrappers
        |> List.map (function
          | Static_wrappers set -> set
          | Dynamic_wrappers get -> get t);
      allow_block;
      gap_rect = View_layout.gap_rect t.layout (Editor_state.doc t.state);
    }

let update_attributes t =
  let attrs facet base =
    Editor_state.facet t.state facet
    |> List.rev
    |> List.map (function
      | Static_attributes attrs -> attrs
      | Dynamic_attributes get -> get t)
    |> View_attributes.combine ~base
  in
  let editor =
    attrs editor_attributes
      [ ("class", if has_focus t then "cm-editor cm-focused" else "cm-editor") ]
  in
  let content =
    let base =
      [
        ("spellcheck", "false");
        ("autocorrect", "off");
        ("autocapitalize", "off");
        ("writingsuggestions", "false");
        ("translate", "no");
        ("contenteditable", string_of_bool (Editor_state.facet t.state editable));
        ("class", "cm-content");
        ("style", "tab-size: " ^ string_of_int (Editor_state.tab_size t.state));
        ("role", "textbox");
        ("aria-multiline", "true");
      ]
    in
    let base =
      if Editor_state.read_only t.state then ("aria-readonly", "true") :: base
      else base
    in
    attrs content_attributes base
  in
  if t.attributes = Some (editor, content) then false
  else (
    t.host.set_attributes ~editor ~content;
    t.attributes <- Some (editor, content);
    true)

let focus_annotation : bool State.Annotation.key = State.Annotation.define ()

let rec dispatch_transactions t transactions =
  match t.dispatch_override with
  | Some dispatch -> dispatch transactions t
  | None -> update t transactions

and update t transactions =
  if t.phase <> Idle then Error Update_in_progress
  else
    let rec resolve index state = function
      | [] -> Ok state
      | tr :: rest ->
          if Edit.start_state tr != state then
            Error (Transaction_start_mismatch index)
          else resolve (index + 1) (Edit.state tr) rest
    in
    match resolve 0 t.state transactions with
    | Error _ as err -> err
    | Ok state ->
        if t.destroyed then (
          t.state <- state;
          Ok ())
        else if
          Editor_state.facet t.state Editor_state.phrases
          != Editor_state.facet state Editor_state.phrases
        then set_state t state
        else
          let start_state = t.state in
          let changes =
            match transactions with
            | [] ->
                Change.empty (State.Text.length (Editor_state.doc start_state))
            | tr :: tail ->
                List.fold_left
                  (fun all tr -> Change.compose all (Edit.changes tr))
                  (Edit.changes tr) tail
          in
          let is_focused = has_focus t in
          let update, redrawn, should_measure, focus_transaction =
            with_phase t Updating (fun () ->
                let focus_changed, focus_transaction =
                  update_focus t transactions state is_focused
                in
                let target = update_scroll t transactions in
                t.scroll_target <- target;
                let previous_decorations =
                  static_decoration_sources start_state
                in
                let next_decorations = static_decoration_sources state in
                if previous_decorations != next_decorations then
                  t.layout_decorations <- static_decorations next_decorations;
                let flags =
                  View_layout.update t.layout ~changes ~target
                    ~decorations:t.layout_decorations state
                in
                let flags = { flags with View_update.focus = focus_changed } in
                if not (Change.is_empty changes) then map_bidi_cache t changes;
                t.state <- state;
                t.pointer <- Pointer.apply_transactions t.pointer transactions;
                let update =
                  View_update.create ~view:t ~start_state ~state ~transactions
                    ~changes ~flags
                in
                (try t.input_update (Published update)
                 with exn -> report t "input update" exn);
                if not (View_update.is_empty update) then
                  update_plugins t (Some update);
                let redrawn = render t ~changes:(Some changes) in
                let attrs_changed = update_attributes t in
                t.host.set_selection (main_selection state);
                ( update,
                  redrawn,
                  redrawn || attrs_changed || Option.is_some target,
                  focus_transaction ))
          in
          if should_measure then schedule t;
          if redrawn then
            View_plugin.doc_view_update t.plugins ~report:(report t) t;
          notify t update;
          Option.iter
            (fun tr ->
              t.host.defer (fun () ->
                  if (not t.destroyed) && t.state == Edit.start_state tr then
                    ignore (dispatch_transactions t [ tr ])))
            focus_transaction;
          Ok ()

and with_phase : type a. t -> phase -> (unit -> a) -> a =
 fun t phase f ->
  t.phase <- phase;
  match f () with
  | value ->
      t.phase <- Idle;
      value
  | exception exn ->
      t.phase <- Idle;
      raise exn

and update_plugins t update =
  View_plugin.synchronize t.plugins
    (Editor_state.facet t.state plugin_sources)
    ~update ~report:(report t) t;
  configure_events t

and notify t update =
  if not (View_update.is_empty update) then
    List.iter
      (fun listen ->
        try listen update with exn -> report t "update listener" exn)
      (Editor_state.facet t.state update_listener)

and update_focus t transactions state focused =
  if
    List.exists
      (fun tr -> Option.is_some (Edit.annotation tr focus_annotation))
      transactions
  then (
    t.notifies_focus <- focused;
    (true, None))
  else if t.notifies_focus = focused then (false, None)
  else (
    t.notifies_focus <- focused;
    let transaction = focus_transaction state focused in
    (Option.is_none transaction, transaction))

and focus_transaction state focused =
  let effects =
    Editor_state.facet state focus_change_effect
    |> List.filter_map (fun get -> get state focused)
  in
  match effects with
  | [] -> None
  | _ ->
      let annotations = [ State.Annotation.of_ focus_annotation true ] in
      Some (Editor_state.update state [ Edit.spec ~effects ~annotations () ])

and update_scroll t transactions =
  let margins = Editor_state.facet t.state cursor_scroll_margin in
  List.fold_left
    (fun pending tr ->
      let pending =
        if Edit.scroll_into_view tr then
          Some
            (Scroll_target.of_selection ~x_margin:margins.x ~y_margin:margins.y
               (main_selection (Edit.state tr)))
        else
          Option.map
            (fun target ->
              Scroll_target.map target (Change.desc (Edit.changes tr)))
            pending
      in
      List.fold_left
        (fun current item ->
          match State.State_effect.get Scroll_target.effect_key item with
          | None -> current
          | Some target -> Some (Scroll_target.clip target (Edit.state tr)))
        pending (Edit.effects tr))
    t.scroll_target transactions

and set_state t state =
  if t.phase <> Idle then Error Update_in_progress
  else if t.destroyed then (
    t.state <- state;
    Ok ())
  else
    let focused = has_focus t in
    with_phase t Updating (fun () ->
        View_plugin.destroy t.plugins ~report:(report t);
        t.state <- state;
        reset_input t;
        (try t.input_update Reset with exn -> report t "input reset" exn);
        t.layout_decorations <-
          static_decorations (static_decoration_sources state);
        t.layout <- make_layout state t.layout_decorations;
        t.bidi_cache <- [];
        t.scroll_target <- None;
        update_plugins t None;
        ignore (render t ~changes:None);
        ignore (update_attributes t);
        t.host.set_selection (main_selection state));
    if focused then t.host.focus ();
    schedule t;
    Ok ()

and cancel_frame t =
  let pending = t.cancel_frame in
  t.cancel_frame <- None;
  Option.iter (fun cancel -> cancel ()) pending

and schedule t =
  if (not t.destroyed) && (not t.measuring) && Option.is_none t.cancel_frame
  then
    t.cancel_frame <-
      Some
        (t.host.request_frame (fun () ->
             t.cancel_frame <- None;
             measure t))

and measure t =
  if (not t.destroyed) && t.phase = Idle && not t.measuring then (
    cancel_frame t;
    t.measuring <- true;
    let start_state = t.state in
    let changes =
      Change.empty (State.Text.length (Editor_state.doc start_state))
    in
    let make_update flags =
      View_update.create ~view:t ~start_state ~state:start_state
        ~transactions:[] ~changes ~flags
    in
    let rec loop passes accumulated =
      let flags, writes =
        with_phase t Reading (fun () ->
            let sample = t.host.read_layout () in
            let flags =
              View_layout.measure t.layout ~sample
                ~line_heights:t.host.measure_blocks
            in
            let writes =
              if flags.View_update.viewport || Measure.is_empty t.measurements
              then Fun.id
              else
                Measure.read t.measurements ~report:(report t "measure read") t
            in
            (flags, writes))
      in
      let update = make_update flags in
      let scrolled =
        with_phase t Updating (fun () ->
            let redrawn =
              if View_update.is_empty update then false
              else (
                update_plugins t (Some update);
                ignore (update_attributes t);
                let redrawn = render t ~changes:(Some changes) in
                if redrawn then
                  View_plugin.doc_view_update t.plugins ~report:(report t) t;
                redrawn)
            in
            writes ();
            if redrawn then t.host.set_selection (main_selection t.state);
            match t.scroll_target with
            | Some target
              when (not flags.viewport) && Measure.is_empty t.measurements -> (
                let handled =
                  (not target.is_snapshot)
                  && List.exists
                       (fun handler ->
                         try handler t target
                         with exn ->
                           report t "scroll handler" exn;
                           false)
                       (Editor_state.facet t.state scroll_handler)
                in
                match
                  if handled then `Unchanged else t.host.scroll_into_view target
                with
                | `Unavailable -> false
                | `Unchanged ->
                    ignore (take_scroll_target t);
                    View_layout.clear_scroll_anchor t.layout;
                    false
                | `Scrolled ->
                    ignore (take_scroll_target t);
                    View_layout.clear_scroll_anchor t.layout;
                    true)
            | None when (not flags.viewport) && Measure.is_empty t.measurements
              ->
                let adjustment = View_layout.scroll_adjustment t.layout in
                View_layout.clear_scroll_anchor t.layout;
                Option.fold ~none:false ~some:t.host.adjust_scroll adjustment
            | _ -> false)
      in
      let accumulated = View_update.union accumulated flags in
      if
        passes > 1
        && (scrolled || flags.viewport || not (Measure.is_empty t.measurements))
      then loop (passes - 1) accumulated
      else accumulated
    in
    let flags =
      Fun.protect
        ~finally:(fun () -> t.measuring <- false)
        (fun () -> loop 6 View_update.no_flags)
    in
    if not (Measure.is_empty t.measurements) then schedule t;
    notify t (make_update flags))

let dispatch t tr = dispatch_transactions t [ tr ]
let dispatch_specs t specs = dispatch t (Editor_state.update t.state specs)

let create ?state ?doc ?selection ?extensions ?scroll_to ?dispatch_transactions
    ?(report_exception =
      fun context exn -> prerr_endline (context ^ ": " ^ Printexc.to_string exn))
    ?(host = View_host.inert) () =
  let state =
    match state with
    | Some state -> state
    | None ->
        Editor_state.create ?doc ?selection ?extensions ~clock:host.now_ms ()
  in
  let scroll_target =
    Option.bind scroll_to (State.State_effect.get Scroll_target.effect_key)
    |> Option.map (fun target -> Scroll_target.clip target state)
  in
  let layout_decorations =
    static_decorations (static_decoration_sources state)
  in
  let layout = make_layout state layout_decorations in
  (if Option.is_some scroll_target then
     let changes = Change.empty (State.Text.length (Editor_state.doc state)) in
     ignore
       (View_layout.update layout ~changes ~target:scroll_target
          ~decorations:layout_decorations state));
  let t =
    {
      host;
      report_exception;
      dispatch_override = dispatch_transactions;
      plugins = View_plugin.create ();
      measurements = Measure.create ();
      state;
      layout;
      layout_decorations;
      bidi_cache = [];
      phase = Idle;
      destroyed = false;
      cancel_frame = None;
      measuring = false;
      notifies_focus = false;
      last_focus_time = None;
      composing = false;
      input = Input.initial;
      pointer = Pointer.initial;
      selection_origin = None;
      keyboard_id = Keymap.create_editor_id ();
      input_update = ignore;
      tab_mode = Disabled;
      scroll_target;
      attributes = None;
      event_names = [];
    }
  in
  with_phase t Updating (fun () ->
      update_plugins t None;
      ignore (render t ~changes:None);
      ignore (update_attributes t);
      t.host.set_selection (main_selection state));
  schedule t;
  t

let destroy t =
  if t.phase <> Idle then Error Update_in_progress
  else if t.destroyed then Ok ()
  else (
    with_phase t Updating (fun () ->
        t.destroyed <- true;
        reset_input t;
        t.input_update <- ignore;
        cancel_frame t;
        Measure.clear t.measurements;
        View_plugin.destroy t.plugins ~report:(report t);
        t.host.destroy ());
    Ok ())

let request_measure ?request t =
  if not t.destroyed then (
    Option.iter (Measure.add t.measurements) request;
    schedule t)

let sync_focus t =
  let focused = has_focus t in
  if t.notifies_focus <> focused && not t.destroyed then
    match focus_transaction t.state focused with
    | Some tr -> ignore (dispatch t tr)
    | None -> ignore (update t [])

let focus t =
  if not t.destroyed then (
    t.host.focus ();
    t.host.defer (fun () -> sync_focus t))

let handle_event t event =
  let handle () =
    if not t.destroyed then
      let observe () =
        match View_event.name event with
        | "focus" ->
            t.last_focus_time <- Some (t.host.now_ms ());
            t.host.defer (fun () -> sync_focus t)
        | "blur" -> t.host.defer (fun () -> sync_focus t)
        | "scroll" -> schedule t
        | _ -> ()
      in
      View_plugin.handle_event t.plugins ~report:(report t) ~observe t event
  in
  if t.phase = Idle then handle () else t.host.defer handle;
  View_event.default_prevented event

let tab_focus_mode t =
  match t.tab_mode with
  | Disabled -> false
  | Enabled -> true
  | Until time -> t.host.now_ms () <= time

let route_tab_key t ~tab ~escape ~modifier =
  if tab && tab_focus_mode t then true
  else (
    (match t.tab_mode with
    | Until _ when not (escape || modifier) -> t.tab_mode <- Disabled
    | _ -> ());
    false)

let set_tab_focus_mode t = function
  | `Toggle ->
      t.tab_mode <-
        (match t.tab_mode with Disabled -> Enabled | _ -> Disabled)
  | `Set enable -> t.tab_mode <- (if enable then Enabled else Disabled)
  | `For_ms duration ->
      if t.tab_mode <> Enabled then
        t.tab_mode <- Until (t.host.now_ms () +. duration)

let read_measured t =
  match t.phase with
  | Updating -> invalid_arg "Reading editor layout during an update"
  | Reading -> ()
  | Idle -> if Option.is_some t.cancel_frame then measure t

let line_block_at t pos = View_layout.line_block_at t.layout pos

let line_block_at_height t height =
  read_measured t;
  View_layout.line_block_at_height t.layout height

let viewport_line_blocks t = View_layout.viewport_line_blocks t.layout
let content_height t = View_layout.content_height t.layout
let text_direction t = View_layout.direction t.layout

let text_direction_at t pos =
  let viewport = viewport t in
  if
    (not (Editor_state.facet t.state per_line_text_direction))
    || pos < viewport.from || pos > viewport.to_
  then text_direction t
  else (
    read_measured t;
    match t.host.line_direction pos with
    | Some Right_to_left -> Bidi.Rtl
    | Some Left_to_right -> Bidi.Ltr
    | None -> text_direction t)

let line_order t (line : State.Text.line) =
  if line.to_ - line.from > Bidi.max_bidi_line then
    (text_direction t, Bidi.trivial_order (line.to_ - line.from))
  else
    let direction = text_direction_at t line.from in
    let sources = Editor_state.facet t.state bidi_isolated_ranges in
    let isolates =
      if sources = [] then []
      else
        let sets = resolve_decorations t sources in
        Bidi.isolates_of_spans line ~iter:(fun emit ->
            ignore
              (Decoration.iter_render_spans sets ~from:line.from ~to_:line.to_
                 ~span:(fun ~from ~to_ ~marks ~open_start ->
                   let active =
                     List.filter_map
                       (fun mark ->
                         match Decoration.bidi_isolate mark with
                         | Some Ltr -> Some (Bidi.Explicit Ltr)
                         | Some Rtl -> Some (Bidi.Explicit Rtl)
                         | Some Auto -> Some Bidi.Auto
                         | None -> None)
                       marks
                   in
                   let open_count = min open_start (List.length active) in
                   emit ~from ~to_ active ~open_count)
                 ~point:(fun ~from:_ ~to_:_ _ ~marks:_ ~open_start:_ ~rank:_ ->
                   ())))
    in
    let spans =
      match
        List.find_opt
          (fun entry ->
            entry.from = line.from && entry.to_ = line.to_
            && entry.direction = direction
            && Bidi.isolates_equal entry.isolates isolates)
          t.bidi_cache
      with
      | Some entry -> entry.spans
      | None ->
          let spans = Bidi.compute_order line.text direction isolates in
          let entry =
            { from = line.from; to_ = line.to_; direction; isolates; spans }
          in
          t.bidi_cache <- entry :: List.take 9 t.bidi_cache;
          spans
    in
    (direction, spans)

let bidi_spans t line = Array.copy (snd (line_order t line))

let skip_atoms t ~old_pos next =
  let ranges =
    List.map (fun source -> source t) (Editor_state.facet t.state atomic_ranges)
  in
  Cursor.skip_atoms ranges ~old_pos next

let observe_selection_origin t origin =
  t.selection_origin <- Some (origin, t.host.now_ms ())

let adjust_input_selection t selection =
  let atoms =
    List.map (fun source -> source t) (Editor_state.facet t.state atomic_ranges)
  in
  Cursor.skip_atoms_for_selection atoms selection

let input_transition t event =
  let input, directives = Input.reduce t.input event in
  t.input <- input;
  t.composing <- Input.composing input;
  directives

let begin_composition t =
  let main = main_selection t.state in
  let spans_blocks =
    (not (Range.is_empty main || Input.started t.input))
    && (line_block_at t (Range.from main)).from
       <> (line_block_at t (Range.to_ main)).from
  in
  let input, directives =
    Input.begin_or_update t.input ~state:t.state
      ~main_spans_line_blocks:spans_blocks
  in
  t.input <- input;
  t.composing <- Input.composing input;
  List.iter
    (fun directive ->
      Option.iter
        (fun tr -> ignore (dispatch t tr))
        (Input.directive_transaction t.state directive))
    directives

let end_composition t ~pending_changes ~android_chrome =
  input_transition t
    (Input.End_observed
       { now_ms = t.host.now_ms (); pending_changes; android_chrome })

let abort_composition t = ignore (input_transition t Input.Abandon)
let end_direct_composition t = ignore (input_transition t Input.End_direct)

let route_input_key t ~safari_desktop ~synthetic =
  let input, route =
    Input.route_key t.input ~now_ms:(t.host.now_ms ()) ~safari_desktop
      ~synthetic
  in
  t.input <- input;
  route

let run_input_key t ~platform ~context event =
  match Keymap.state_map ~platform t.state with
  | Error (Keymap.Prefix_conflict key) ->
      report t "keymap compilation" (Invalid_argument key);
      {
        Keymap.handled = false;
        prevent_default = false;
        stop_propagation = false;
      }
  | Ok map ->
      Keymap.dispatch_state map context ~now_ms:(t.host.now_ms ())
        ~editor:t.keyboard_id event
        ~state:(fun () -> t.state)
        ~dispatch_transaction:(fun tr -> ignore (dispatch t tr))

let observe_input_selection t range =
  let current = Editor_state.selection t.state in
  let main = Selection.main current in
  if
    Range.anchor main = Range.anchor range && Range.head main = Range.head range
  then Unchanged
  else
    let selection =
      if Input.started t.input || Input.has_pending_change t.input then
        Selection.replace_range current range
      else Selection.create [ range ]
    in
    let recent_origin =
      Option.bind t.selection_origin (fun (origin, time) ->
          if t.host.now_ms () -. time < 50. then Some origin else None)
    in
    match
      Domchange.selection_transaction
        ~skip_pointer_atoms:(adjust_input_selection t) t.state
        ~has_focus:(has_focus t)
        ~editable:(Editor_state.facet t.state editable)
        ~recent_origin selection
    with
    | None -> Unchanged
    | Some tr -> if Result.is_ok (dispatch t tr) then Applied else Restore

let apply_input_edit t ~new_main ~composition_span_after (edit : Domchange.edit)
    =
  let start_state = t.state in
  if Editor_state.read_only start_state then Restore
  else
    let main = main_selection start_state in
    let boundary = Range.head main in
    let atomic_boundary =
      if boundary = edit.replaced.from_ && Range.is_empty main then
        let next = skip_atoms t ~old_pos:main (Range.cursor boundary) in
        let pos = Range.head next in
        if pos <> boundary then Some pos else None
      else None
    in
    let handle edit ~default =
      Editor_state.facet start_state input_handler
      |> List.exists (fun handler ->
          try handler t edit ~default
          with exn ->
            report t "input handler" exn;
            false)
    in
    let update_input input =
      t.input <- input;
      t.composing <- Input.composing input
    in
    let _, transaction =
      Domchange.apply_edit ~handle ~update_input t.input ~state:start_state
        ~now_ms:(t.host.now_ms ()) ~new_main ~composition_span_after
        ~atomic_boundary edit
    in
    match transaction with
    | None -> Handled
    | Some tr ->
        if Result.is_ok (dispatch t tr) && t.state != start_state then Applied
        else Restore

let run_pointer t ~platform ~layout event =
  let context : Pointer.context =
    {
      state = t.state;
      focused = has_focus t;
      platform;
      layout;
      adjust_selection = adjust_input_selection t;
    }
  in
  let pointer, effects = Pointer.step context t.pointer event in
  t.pointer <- pointer;
  if effects.record_pointer_origin || Option.is_some effects.transaction then
    observe_selection_origin t Domchange.Pointer;
  if effects.focus_without_scroll then focus t;
  Option.iter (fun tr -> ignore (dispatch t tr)) effects.transaction;
  effects.prevent_default

let pointer_active t = Pointer.gesture_active t.pointer
let pointer_scroll t = Pointer.scroll_intent t.pointer

let move_by_char ?by t ~start ~forward =
  Cursor.move_by_char ?by ~doc:(Editor_state.doc t.state)
    ~line_order:(line_order t) ~start ~forward ()
  |> skip_atoms t ~old_pos:start

let move_by_group t ~start ~forward =
  let categorize =
    Editor_state.char_categorizer t.state (State.Selection_range.head start)
  in
  Cursor.move_by_group ~categorize ~doc:(Editor_state.doc t.state)
    ~line_order:(line_order t) ~start ~forward
  |> skip_atoms t ~old_pos:start

let move_to_line_boundary t ~start ~forward =
  let block = line_block_at t (State.Selection_range.head start) in
  Cursor.line_boundary ~from:block.from
    ~to_:(View_state.block_end block)
    ~forward
  |> skip_atoms t ~old_pos:start

let length t = State.Text.length (Editor_state.doc t.state)

let coords_at_pos ?(assoc = 1) t pos =
  read_measured t;
  if t.destroyed || pos < 0 || pos > length t then None
  else t.host.caret_rect ~assoc pos

let coords_for_char t pos =
  read_measured t;
  if t.destroyed || pos < 0 || pos >= length t then None
  else t.host.grapheme_rect pos

let pos_and_side_at_coords ?(precise = true) t (point : View_host.point) =
  read_measured t;
  if t.destroyed || not (Float.is_finite point.x && Float.is_finite point.y)
  then None
  else
    match t.host.hit_test ~precise point with
    | Some hit when hit.pos >= 0 && hit.pos <= length t -> Some hit
    | _ when precise -> None
    | _ -> View_layout.estimate_hit t.layout point

let pos_at_coords ?precise t point =
  Option.map
    (fun hit -> hit.View_host.pos)
    (pos_and_side_at_coords ?precise t point)
