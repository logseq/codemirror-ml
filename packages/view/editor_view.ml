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
  keymap_editor : Keymap.editor_id;
  mutable host_plugins : t View_plugin.source list;
  mutable plugin_cache :
    (t View_plugin.source list * t View_plugin.source list) option;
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
  mutable input_update : t input_update -> unit;
  mutable tab_mode : tab_mode;
  mutable scroll_target : Scroll_target.t option;
  mutable attributes : (View_attributes.t * View_attributes.t) option;
  mutable event_names : string list;
  mutable current_panels : Panel_ui.t list;
  mutable current_styles : Style_mod.t list;
  mutable has_overlays : bool;
}

type view = t
type update = t View_update.t
type command = t -> bool
type key_binding = Keymap.state_binding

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
let current_panels t = t.current_panels

let panel_has_focus ?field t id =
  (not t.destroyed) && t.host.panel_has_focus ~field id

let focus_panel t id focus =
  if not t.destroyed then t.host.focus_panel id focus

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
let panels : (t -> Panel_ui.t option, _) Facet.t = Facet.define_list ()
let panel_mount_focus : (string * Panel_ui.focus, _) Facet.t = Facet.define_list ()
let style_modules : (Style_mod.t, _) Facet.t = Facet.define_list ()
let announce : State.Utf16.t State.State_effect.key = State.State_effect.define ()
let history_input : [ `Undo | `Redo ] View_event.key =
  View_event.define "beforeinput"

let keymap = Keymap.keymap
let keymap_key : t State.Typed_key.t = State.Typed_key.create ()
let key_binding = Keymap.context_binding keymap_key
let keymap_context = Keymap.create_context ()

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

let rectangular_selection = Facet.define ~combine:(List.exists Fun.id) ()
let rectangular_selection_enabled t =
  Editor_state.facet t.state rectangular_selection

let cursor_scroll_margin =
  Facet.define ~compare:( = )
    ~combine:(function
      | margin :: _ -> margin | [] -> View_host.{ x = 5.; y = 5. })
    ()

let line_wrapping =
  Facet.of_ content_attributes
    (Static_attributes [ ("class", "cm-lineWrapping") ])

let style_module = style_modules
let theme_class : (string, _) Facet.t = Facet.define_list ()
let dark_theme = Facet.define ~combine:(List.exists Fun.id) ()

let theme_classes t =
  let mode =
    if Editor_state.facet t.state dark_theme then Theme.dark_class
    else Theme.light_class
  in
  String.concat " "
    (Theme.base_class :: mode :: Editor_state.facet t.state theme_class)

let theme ?(dark = false) spec =
  let class_name = Style_mod.new_name () in
  Result.map
    (fun css ->
      State.Extension.group
        [
          Facet.of_ theme_class class_name;
          Facet.of_ style_module css;
          (if dark then Facet.of_ dark_theme true else State.Extension.empty);
        ])
    (Theme.compile_theme ~class_name spec)

let base_theme spec =
  Result.map
    (fun css -> State.Precedence.lowest (Facet.of_ style_module css))
    (Theme.compile_base_theme spec)

let plugin_sources : (t View_plugin.source, _) Facet.t =
  Facet.define ~combine:View_plugin.unique ~compare:View_plugin.same_sources ()

let overlays : (t -> Overlay.t list, _) Facet.t = Facet.define_list ()
let now_ms t = t.host.now_ms ()
let overlay_rect t = t.host.overlay_rect
let compare_text t = t.host.compare_text
let set_timeout t ~delay_ms callback =
  t.host.set_timeout ~delay_ms (fun () -> if not t.destroyed then callback ())
let defer t callback =
  t.host.defer (fun () -> if not t.destroyed then callback ())

let report t context exn =
  match Editor_state.facet t.state exception_sink with
  | [] -> t.report_exception context exn
  | sink :: _ -> sink exn

let log_exception = report
let has_overlay_focus t = not t.destroyed && t.host.has_overlay_focus ()
let keyboard_platform t = t.host.keymap_platform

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
      ("blur" :: "focus" :: "scroll" :: "keydown" :: View_plugin.event_names t.plugins)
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

let sync_panels t =
  let previous = t.current_panels in
  let sources = Editor_state.facet t.state panels in
  let next =
    List.filter_map
      (fun source ->
        try source t
        with exn ->
          report t "panel" exn;
          None)
      sources
    |> List.stable_sort (fun (a : Panel_ui.t) (b : Panel_ui.t) ->
           Int.compare a.position b.position)
  in
  let changed =
    not (List.equal
      (fun (a : Panel_ui.t) (b : Panel_ui.t) ->
        a.id = b.id && a.class_name = b.class_name && a.top = b.top
        && a.controls = b.controls)
      previous next)
  in
  if not (List.equal ( == ) previous next) then (
    t.host.sync_panels next;
    t.current_panels <- next;
    let focus_requests = Editor_state.facet t.state panel_mount_focus in
    List.iter
      (fun (id, focus) ->
        let has_id (panel : Panel_ui.t) = panel.id = id in
        if List.exists has_id next && not (List.exists has_id previous) then
          t.host.focus_panel id focus)
      focus_requests);
  changed

let publish_announcements t transactions =
  let messages =
    List.concat_map
      (fun tr ->
        List.filter_map (State.State_effect.get announce) (Edit.effects tr))
      transactions
  in
  if messages <> [] then t.host.announce messages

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

let render_overlays t =
  let sources = Editor_state.facet t.state overlays in
  if sources = [] && not t.has_overlays then false
  else
    let next =
      List.concat_map (fun source ->
          try source t with exn ->
            report t "overlay source" exn;
            [])
        sources
    in
    t.has_overlays <- next <> [];
    t.host.render_overlays next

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
  let drawn = t.host.render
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
  in
  render_overlays t || drawn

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
    let base = if has_focus t then "cm-editor cm-focused " else "cm-editor " in
    attrs editor_attributes [ ("class", base ^ theme_classes t) ]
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
                let panels_changed = sync_panels t in
                publish_announcements t transactions;
                t.host.set_selection (main_selection state);
                ( update,
                  redrawn,
                  redrawn || attrs_changed || panels_changed || Option.is_some target,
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
  let state_sources = Editor_state.facet t.state plugin_sources in
  let sources =
    match (t.host_plugins, t.plugin_cache) with
    | [], _ -> state_sources
    | _, Some (previous, combined) when state_sources == previous -> combined
    | host_sources, _ ->
        let combined = View_plugin.unique (host_sources @ state_sources) in
        t.plugin_cache <- Some (state_sources, combined);
        combined
  in
  View_plugin.synchronize t.plugins sources ~update ~report:(report t) t;
  let styles = Editor_state.facet t.state style_modules in
  if t.current_styles != styles then (
    t.current_styles <- styles;
    if styles <> [] then t.host.mount_styles (List.rev styles));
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
        ignore (sync_panels t);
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
              if View_update.is_empty update then (
                ignore (render_overlays t);
                false)
              else (
                update_plugins t (Some update);
                ignore (update_attributes t);
                ignore (sync_panels t);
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
      keymap_editor = Keymap.create_editor_id ();
      host_plugins = [];
      plugin_cache = None;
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
      input_update = ignore;
      tab_mode = Disabled;
      scroll_target;
      attributes = None;
      event_names = [];
      current_panels = [];
      current_styles = [];
      has_overlays = false;
    }
  in
  with_phase t Updating (fun () ->
      update_plugins t None;
      ignore (render t ~changes:None);
      ignore (update_attributes t);
      ignore (sync_panels t);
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
        if t.current_panels <> [] then t.host.sync_panels [];
        t.current_panels <- [];
        t.host_plugins <- [];
        t.plugin_cache <- None;
        t.host.destroy ());
    Ok ())

let report_exception = report

let attach_host_plugin t plugin arg =
  if t.phase <> Idle then Error Update_in_progress
  else if t.destroyed then Ok ()
  else (
    with_phase t Updating (fun () ->
        let source = View_plugin.source plugin arg in
        t.host_plugins <- View_plugin.unique (t.host_plugins @ [ source ]);
        t.plugin_cache <- None;
        update_plugins t None);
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

let unhandled_key : Keymap.dispatch_result =
  { handled = false; prevent_default = false; stop_propagation = false }

let run_scope_handlers ?scope t event =
  if t.destroyed || t.phase <> Idle then unhandled_key
  else
    match Keymap.state_map ~platform:t.host.keymap_platform t.state with
    | Error (Prefix_conflict prefix) ->
        report t "keymap" (Invalid_argument ("conflicting prefix " ^ prefix));
        unhandled_key
    | Ok map -> (
        try
          Keymap.dispatch_state map keymap_context ~now_ms:(t.host.now_ms ())
            ~editor:t.keymap_editor ?scope ~context_value:(Keymap.Context (keymap_key, t))
            event ~state:(fun () -> t.state)
            ~dispatch_transaction:(fun tr -> ignore (dispatch t tr))
        with exn ->
          report t "keymap" exn;
          unhandled_key)

let handle_keydown t (event : Keymap.event) =
  let name = Keymap.key_name event.key in
  if t.composing || (name = "Tab" && tab_focus_mode t) then unhandled_key
  else (
    (match t.tab_mode with
    | Until _ when name <> "Escape" && not event.is_modifier -> t.tab_mode <- Disabled
    | _ -> ());
    let result = run_scope_handlers t event in
    if name = "Escape" && not result.prevent_default then
      set_tab_focus_mode t (`For_ms 2_000.);
    result)

let handle_event t event =
  let handle () =
    if not t.destroyed then (
      let observe () =
        match View_event.name event with
        | "focus" ->
            t.last_focus_time <- Some (t.host.now_ms ());
            t.host.defer (fun () -> sync_focus t)
        | "blur" -> t.host.defer (fun () -> sync_focus t)
        | "scroll" -> schedule t
        | _ -> ()
      in
      View_plugin.handle_event t.plugins ~report:(report t) ~observe t event;
      if
        not (View_event.default_prevented event)
        && not (View_event.propagation_stopped event)
      then
        Option.iter
          (fun key ->
            let result = handle_keydown t key in
            if result.prevent_default then View_event.prevent_default event;
            if result.stop_propagation then View_event.stop_propagation event)
          (View_event.get View_event.keyboard event))
  in
  if t.phase = Idle then handle () else t.host.defer handle;
  View_event.default_prevented event

let read_measured t =
  match t.phase with
  | Updating -> invalid_arg "Reading editor layout during an update"
  | Reading -> ()
  | Idle -> if Option.is_some t.cancel_frame then measure t

let line_block_at t pos = View_layout.line_block_at t.layout pos

let line_block_at_height t height =
  read_measured t;
  View_layout.line_block_at_height t.layout height

let element_at_height t height =
  read_measured t;
  View_layout.element_at_height t.layout height

let document_top t =
  read_measured t;
  View_layout.document_top t.layout

let viewport_line_blocks t = View_layout.viewport_line_blocks t.layout
let content_height t = View_layout.content_height t.layout
let document_padding_top t = View_layout.document_padding_top t.layout
let scale_y t = View_layout.scale_y t.layout
let text_direction t = View_layout.direction t.layout
let layout_scale t = View_layout.scale t.layout

let measured_text_direction_at t pos =
  let viewport = viewport t in
  if
    (not (Editor_state.facet t.state per_line_text_direction))
    || pos < viewport.from || pos > viewport.to_
  then text_direction t
  else
    match t.host.line_direction pos with
    | Some Right_to_left -> Bidi.Rtl
    | Some Left_to_right -> Bidi.Ltr
    | None -> text_direction t

let text_direction_at t pos =
  let viewport = viewport t in
  if
    Editor_state.facet t.state per_line_text_direction
    && viewport.from <= pos && pos <= viewport.to_
  then read_measured t;
  measured_text_direction_at t pos

let line_order ?(read = true) t (line : State.Text.line) =
  if line.to_ - line.from > Bidi.max_bidi_line then
    (text_direction t, Bidi.trivial_order (line.to_ - line.from))
  else
    let direction =
      if read then text_direction_at t line.from
      else measured_text_direction_at t line.from
    in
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

let measured_bidi_order t pos =
  let doc = Editor_state.doc t.state in
  let (line : State.Text.line_bounds) = State.Text.line_bounds_at doc pos in
  let length = line.to_ - line.from in
  let direction, spans =
    if length > Bidi.max_bidi_line then
      (measured_text_direction_at t line.from, Bidi.trivial_order length)
    else
      let direction, spans =
        line_order ~read:false t (State.Text.line doc line.number)
      in
      (direction, Array.copy spans)
  in
  (line, direction, spans)

let bidi_spans t line = Array.copy (snd (line_order t line))

let cursor_atoms t =
  List.map (fun source -> source t) (Editor_state.facet t.state atomic_ranges)

let skip_atoms t ~old_pos next =
  Cursor.skip_atoms (cursor_atoms t) ~old_pos next

let skip_atomic_for_deletion t ~forward pos =
  let pos = ref pos in
  List.iter
    (fun (Atomic_ranges ranges) ->
      State.Range_set.between ranges ~from:!pos ~to_:!pos (fun from to_ _ ->
          if from < !pos && !pos < to_ then pos := if forward then to_ else from;
          true))
    (cursor_atoms t);
  !pos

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

let length t = State.Text.length (Editor_state.doc t.state)

let coords_at_pos ?(assoc = 1) t pos =
  read_measured t;
  if t.destroyed || pos < 0 || pos > length t then None
  else t.host.caret_rect ~assoc pos

let coords_for_char t pos =
  read_measured t;
  if t.destroyed || pos < 0 || pos >= length t then None
  else t.host.grapheme_rect pos

let measure_drop_cursor t pos =
  Option.map t.host.measure_drop_cursor (coords_at_pos t pos)

let draw_drop_cursor t = t.host.draw_drop_cursor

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

let rectangle_document state : Rectangular_selection.document =
  let doc = Editor_state.doc state in
  let line (line : State.Text.line_bounds) : Rectangular_selection.line =
    let text = lazy ((State.Text.line doc line.number).text) in
    {
      number = line.number;
      from = line.from;
      length = line.to_ - line.from;
      code_unit_at = (fun offset -> State.Utf16.get (Lazy.force text) offset);
      next_cluster_break =
        (fun offset -> State.Grapheme.find_cluster_break (Lazy.force text) offset);
    }
  in
  {
    line_at = (fun pos -> line (State.Text.line_bounds_at doc pos));
    line = (fun number -> line (State.Text.line_bounds doc number));
    tab_size = Editor_state.tab_size state;
  }

let rectangle_style t (down : Pointer.mouse_down) =
  let module Rect = Rectangular_selection in
  let geometry () : Rect.geometry =
    read_measured t;
    {
      position_at = (fun at -> pos_at_coords ~precise:false t { x = at.x; y = at.y });
      viewport_start_x =
        (fun () ->
          Option.map (fun (box : View_host.rect) -> box.left)
            (coords_at_pos t (viewport t).from));
      default_character_width = (View_layout.metrics t.layout).char_width;
    }
  in
  let create_selection ranges ~append =
    let ranges =
      List.map
        (fun (range : Rect.raw_range) ->
          State.Selection_range.range ~anchor:range.anchor range.head)
        ranges
    in
    let additional = Option.fold ~none:[] ~some:State.Editor_selection.ranges append in
    State.Editor_selection.create (ranges @ additional)
  in
  let rec style drag : Pointer.selection_style =
    {
      select =
        (fun state (at : Pointer.point) ~multiple ->
          Rect.drag_selection ~document:(rectangle_document state)
            ~geometry:(geometry ()) ~create_selection ~multiple drag
            { x = at.x; y = at.y });
      map =
        (fun ~before ~after change ->
          let mapping : (_, _) Rect.change_mapping =
            {
              map_pos_before = (fun change pos -> State.Change_desc.map_pos change pos);
              map_selection = (fun change selection -> State.Editor_selection.map selection change);
            }
          in
          style
            (Rect.rebase_drag ~before:(rectangle_document before)
               ~after:(rectangle_document after) ~mapping ~change drag));
    }
  in
  let { Pointer.shift; meta; ctrl } = down.modifiers in
  let event : Rect.mouse_down =
    {
      pointer = { x = down.at.x; y = down.at.y };
      button = (if down.button = Primary then 0 else -1);
      modifiers = { alt = true; shift; meta; control = ctrl };
    }
  in
  Rect.begin_drag ~document:(rectangle_document t.state) ~geometry:(geometry ())
    ~selection:(Editor_state.selection t.state) event
  |> Option.map style

let run_pointer ?(alt = false) t ~platform ~layout event =
  let style =
    match event with
    | Pointer.Mouse_down down when alt && rectangular_selection_enabled t ->
        rectangle_style t down
    | _ -> None
  in
  let context : Pointer.context =
    {
      state = t.state;
      focused = has_focus t;
      platform;
      layout;
      adjust_selection = adjust_input_selection t;
    }
  in
  let pointer, effects = Pointer.step ?style context t.pointer event in
  t.pointer <- pointer;
  if effects.record_pointer_origin || Option.is_some effects.transaction then
    observe_selection_origin t Domchange.Pointer;
  if effects.focus_without_scroll then focus t;
  Option.iter (fun tr -> ignore (dispatch t tr)) effects.transaction;
  effects.prevent_default

(* Cursor geometry adapted from CodeMirror View 6.44.2 (MIT, see LICENSE). *)
let default_line_height t = (View_layout.metrics t.layout).line_height
let wrapping t = (View_layout.metrics t.layout).line_wrapping

let motion_geometry t =
  read_measured t;
  match t.host.motion_geometry () with
  | Some geometry -> geometry
  | None ->
      let editor_rect, content_rect, scroll_client_height =
        match View_layout.sample t.layout with
        | Some sample ->
            let top =
              sample.document_origin.y -. (sample.padding_top *. sample.scale.y)
            in
            let left = sample.document_origin.x in
            ( sample.viewport,
              ({
                 left;
                 top;
                 right = left +. (sample.content_width *. sample.scale.x);
                 bottom =
                   top
                   +. (sample.content_height +. sample.padding_top
                     +. sample.padding_bottom)
                      *. sample.scale.y;
               }
                : View_host.rect),
              sample.editor_size.y )
        | None ->
            let rect : View_host.rect =
              {
                left = 0.;
                right = infinity;
                top = 0.;
                bottom = View_layout.document_height t.layout;
              }
            in
            (rect, rect, rect.bottom)
      in
      {
        editor_rect;
        content_rect;
        scroll_rect = editor_rect;
        scroll_client_height;
        scroll_height = content_rect.bottom -. content_rect.top;
        window_inner_height = editor_rect.bottom -. editor_rect.top;
      }

let word_boundaries t text = t.host.word_boundaries text

type scroll_margins = { top : float; bottom : float }

let scroll_margins : (t -> scroll_margins option, _) Facet.t =
  Facet.define_list ()

let block_at t pos side =
  let line = line_block_at t pos in
  match line.content with
  | Composite blocks ->
      let rec find best = function
        | [] -> best
        | (block : View_state.block_info) :: _ when block.from > pos -> best
        | block :: rest ->
            let to_ = View_state.block_end block in
            if to_ < pos then find best rest
            else if block.from < pos && pos < to_ then Some block
            else
              let best =
                match (block.content, best) with
                | _, None -> Some block
                | Text _, Some previous -> (
                    match previous.View_state.content with
                    | Text _
                      when not
                             (if side < 0 then block.from < pos else to_ > pos)
                      ->
                        best
                    | _ -> Some block)
                | _ -> best
              in
              find best rest
      in
      Option.value (find None blocks) ~default:line
  | _ -> line

let move_to_line_boundary ?(include_wrap = true) t ~start ~forward =
  let module Range = State.Selection_range in
  let pos = Range.head start and assoc = Range.assoc start in
  let block = block_at t pos (if assoc = 0 then -1 else assoc) in
  let wrapped =
    match block.content with
    | Text line_breaks when include_wrap && (wrapping t || line_breaks > 0) ->
        let pos = if assoc < 0 && pos > block.from then pos - 1 else pos in
        Option.bind (coords_at_pos t pos) (fun coords ->
            let editor = (motion_geometry t).editor_rect in
            let rtl = text_direction_at t block.from = Bidi.Rtl in
            let x =
              if forward <> rtl then editor.right -. 1. else editor.left +. 1.
            in
            let y = (coords.top +. coords.bottom) /. 2. in
            Option.map
              (fun (hit : View_host.hit) ->
                Range.cursor ~assoc:hit.assoc hit.pos)
              (pos_and_side_at_coords t { x; y }))
    | _ -> None
  in
  match wrapped with
  | Some cursor -> cursor
  | None ->
      Cursor.line_boundary ~from:block.from
        ~to_:(View_state.block_end block)
        ~forward

let vertical_hit t ~content ~document_top ~forward (point : View_host.point) =
  let metrics = View_layout.metrics t.layout in
  let doc_height = View_layout.document_height t.layout in
  let visible = viewport t in
  let estimate (block : View_state.block_info) ~to_ ~offscreen y : View_host.hit =
    let x = point.x -. content.View_host.left in
    let column =
      if offscreen && Option.is_some (View_layout.sample t.layout) then
        x *. metrics.char_width
      else x /. metrics.char_width
    in
    let wrap_offset =
      if metrics.line_wrapping && block.height > metrics.line_height *. 1.5 then
        let padding = (metrics.line_height -. metrics.text_height) *. 0.5 in
        Float.floor ((y -. block.top -. padding) /. metrics.text_height)
        *. metrics.line_length
      else 0.
    in
    let column =
      min (float_of_int max_int /. 2.)
        (max 0. (Float.floor (column +. 0.5) +. wrap_offset))
      |> int_of_float
    in
    let text =
      State.Text.slice_string (Editor_state.doc t.state) ~from:block.from ~to_ ()
    in
    let offset =
      State.Column.find_column ~tab_size:(Editor_state.tab_size t.state) ~column
        text
      |> Option.value ~default:block.length
    in
    { pos = block.from + offset; assoc = (if offset = 0 then 1 else -1) }
  in
  let half_text = max 0.5 (metrics.text_height /. 2.) in
  let rec scan y : View_host.hit =
    if y < 0. then { pos = 0; assoc = 1 }
    else if y > doc_height then { pos = length t; assoc = -1 }
    else
      let block = View_layout.element_at_height t.layout y in
      let to_ = View_state.block_end block in
      let next () =
        scan (if forward then View_state.block_bottom block +. half_text
              else block.top -. half_text)
      in
      let offscreen = visible.from >= to_ || visible.to_ <= block.from in
      match block.content with
      | Text _ -> (
          let client_y = y +. document_top in
          let beyond_viewport =
            if forward then block.from > visible.to_ else to_ < visible.from
          in
          let in_padding =
            (not beyond_viewport)
            && Option.exists
                 (fun (rect : View_host.rect) ->
                   if forward then rect.bottom < client_y else rect.top > client_y)
                 (t.host.caret_rect ~assoc:(if forward then -1 else 1)
                    (if forward then to_ else block.from))
          in
          if in_padding then next ()
          else if offscreen then estimate block ~to_ ~offscreen y
          else
            match t.host.hit_test ~precise:false { point with y = client_y } with
            | Some hit when hit.pos >= block.from && hit.pos <= to_ -> hit
            | _ -> estimate block ~to_ ~offscreen y)
      | _ -> next ()
  in
  scan (point.y -. document_top)

let move_vertically ?distance t ~start ~forward =
  let module Range = State.Selection_range in
  let pos = Range.head start and assoc = Range.assoc start in
  let next =
    if pos = if forward then length t else 0 then Range.cursor ~assoc pos
    else
      let { View_host.content_rect = content; _ } = motion_geometry t in
      let document_top = document_top t in
      let metrics = View_layout.metrics t.layout in
      let caret_assoc =
        if assoc <> 0 then assoc
        else if if Range.is_empty start then forward else Range.from start = pos
        then 1
        else -1
      in
      let goal, start_y =
        match coords_at_pos ~assoc:caret_assoc t pos with
        | Some rect ->
            ( rect.left -. content.left,
              if forward then rect.bottom else rect.top )
        | None ->
            let block = line_block_at t pos in
            ( min
                (content.right -. content.left)
                (metrics.char_width *. float_of_int (pos - block.from)),
              document_top
              +. if forward then View_state.block_bottom block else block.top )
      in
      let goal = Option.value (Range.goal_column_px start) ~default:goal in
      let half_text = max 1. (Float.floor (metrics.text_height /. 2.)) in
      let distance = Option.value distance ~default:half_text in
      let direction = if forward then 1. else -1. in
      let rec scan distance =
        let y = start_y +. (direction *. distance) in
        let hit =
          vertical_hit t ~content ~document_top ~forward
            { x = content.left +. goal; y }
        in
        if if forward then y > content.bottom else y < content.top then
          Range.cursor ~assoc:hit.assoc hit.pos
        else
          match coords_at_pos ~assoc:hit.assoc t hit.pos with
          | Some rect
            when let mid = (rect.top +. rect.bottom) /. 2. in
                 if forward then mid <= start_y else mid >= start_y ->
              scan (distance +. half_text)
          | _ -> Range.cursor ~assoc:hit.assoc ~goal_column_px:goal hit.pos
      in
      scan distance
  in
  skip_atoms t ~old_pos:start next

(* The tooltip extension and hover state machine follow upstream src/tooltip.ts. *)
module Tooltip_input = View_host.Tooltip_surface
module Hover_field = State.State_field
module Hover_effect = State.State_effect

type tooltip = t Tooltip.t
type hover_value = { tips : tooltip list; until : (Edit.t -> bool) option }

type pending_hover = {
  pos : int;
  from_pointer : bool;
  mutable cancel : (unit -> unit) option;
  mutable settled : bool;
}

type hover_pointer = {
  at : View_host.point;
  in_content : bool;
  widget_pos : int option;
  time : float;
}

type hover_runtime = {
  owner : t;
  field : hover_value Hover_field.t;
  source : t -> int -> Tooltip.side -> t Tooltip.hover_result;
  set_hover : hover_value Hover_effect.key;
  hover_time : float;
  mutable active : bool;
  mutable last_pointer : hover_pointer option;
  mutable wait : (unit -> unit) option;
  mutable restart : (unit -> unit) option;
  mutable pending : pending_hover option;
}

type hover = {
  field : hover_value Hover_field.t;
  extension : State.Extension.t;
}

let empty_hover = { tips = []; until = None }

let close_hover_effect : hover_value Hover_field.t option Hover_effect.key =
  Hover_effect.define ()

let close_hover_tooltips = Hover_effect.of_ close_hover_effect None

let close_hover_tooltip hover =
  Hover_effect.of_ close_hover_effect (Some hover.field)

let closes_hover field item =
  match Hover_effect.get close_hover_effect item with
  | Some None -> true
  | Some (Some target) -> field == target
  | None -> false

let hover_sources : ((unit, hover_runtime) Plugin.t, _) Facet.t =
  Facet.define_list ()

let hover_tips : (tooltip list, tooltip list) Facet.t =
  Facet.define ~combine:List.concat ~compare:(List.equal ( == )) ()

let has_hover_tooltips state = Editor_state.facet state hover_tips <> []

let hover_active (hover : hover) state =
  match Editor_state.field_opt state hover.field with
  | Some value -> value.tips
  | None -> []

let tooltip_config : (t Tooltip.config, t Tooltip.config) Facet.t =
  Facet.define ~combine:Tooltip.combine_config ()

let tooltips config = Facet.of_ tooltip_config config

type tooltip_display = {
  facet : (tooltip option, tooltip option list) Facet.t;
  manager : t Tooltip_manager.t option;
  mutable input : tooltip option list;
  mutable config : t Tooltip.config;
}

let hide_hover_on_leave view toward_editor =
  if not toward_editor then
    let effects =
      Editor_state.facet view.state hover_sources
      |> List.filter_map (fun source ->
          Option.bind (plugin view source) (fun (hover : hover_runtime) ->
              let { tips; until } = Editor_state.field view.state hover.field in
              if tips <> [] && Option.is_none until then
                Some (Hover_effect.of_ hover.set_hover empty_hover)
              else None))
    in
    if effects <> [] then ignore (dispatch_specs view [ Edit.spec ~effects () ])

let hover_marker _ = Tooltip.contents Tooltip_input.Empty

let update_tooltip_display display ?update view =
  let input = Editor_state.facet view.state display.facet in
  let config = Editor_state.facet view.state tooltip_config in
  let changed = input != display.input || config != display.config in
  Option.iter
    (fun manager ->
      if changed then (
        display.input <- input;
        display.config <- config;
        let entries =
          input
          |> List.filter_map (function
            | None -> None
            | Some (tip : tooltip) when tip.create == hover_marker ->
                Some
                  (Tooltip_manager.Hover
                     (Editor_state.facet view.state hover_tips))
            | Some tip -> Some (Tooltip_manager.Tip tip))
        in
        Tooltip_manager.reconcile manager ?update config entries)
      else
        Option.iter
          (fun update ->
            Tooltip_manager.update manager update;
            if
              View_update.geometry_changed update
              || View_update.viewport_changed update
            then Tooltip_manager.refresh manager)
          update)
    display.manager

let tooltip_plugin =
  let spec =
    {
      View_plugin.default_spec with
      update =
        (fun display update ->
          update_tooltip_display display ~update (View_update.view update));
      destroy =
        (fun display -> Option.iter Tooltip_manager.destroy display.manager);
      event_observers =
        [
          ( "scroll",
            fun display _ _ ->
              Option.iter Tooltip_manager.refresh display.manager );
        ];
    }
  in
  Plugin.define ~spec (fun view facet ->
      let config = Editor_state.facet view.state tooltip_config in
      let manager =
        Option.map
          (fun surface ->
            let hooks : (_, _) Tooltip_manager.hooks =
              {
                request = (fun request -> request_measure ~request view);
                in_view = (fun () -> in_view view);
                coords = coords_at_pos view;
                direction =
                  (fun () ->
                    match text_direction view with
                    | Bidi.Ltr -> View_host.Left_to_right
                    | Rtl -> Right_to_left);
                line_height =
                  (fun () -> (View_layout.metrics view.layout).line_height);
                leave = hide_hover_on_leave view;
                report = report view;
              }
            in
            Tooltip_manager.create ~surface ~view ~hooks config)
          view.host.tooltip_surface
      in
      let display = { facet; manager; input = []; config } in
      update_tooltip_display display view;
      display)

let show_tooltip = Facet.define_list ~enables:(Plugin.of_ tooltip_plugin) ()

let hover_host =
  Facet.compute show_tooltip
    [ Facet.dependency hover_tips ]
    (fun state ->
      match Editor_state.facet state hover_tips with
      | [] -> None
      | first :: _ -> Some (Tooltip.make ~pos:first.pos hover_marker))

let get_tooltip view tip =
  Option.bind (plugin view tooltip_plugin) (fun display ->
      Option.bind display.manager (fun manager ->
          Tooltip_manager.get manager tip))

let reposition_tooltips view =
  Option.iter
    (fun display -> Option.iter Tooltip_manager.refresh display.manager)
    (plugin view tooltip_plugin)

let hover_node view =
  Option.bind (plugin view tooltip_plugin) (fun display ->
      Option.bind display.manager Tooltip_manager.hover_node)

let current_hover (hover : hover_runtime) =
  Option.value
    (Editor_state.field_opt hover.owner.state hover.field)
    ~default:empty_hover

let run_hover_effect (hover : hover_runtime) value =
  let owner = hover.owner in
  let run () =
    if hover.active && (not owner.destroyed) && owner.phase = Idle then
      ignore
        (dispatch_specs owner
           [ Edit.spec ~effects:[ Hover_effect.of_ hover.set_hover value ] () ])
  in
  if owner.phase = Idle then run () else owner.host.defer run

let cancel_timer = Option.iter (fun cancel -> cancel ())

let cancel_lookup (hover : hover_runtime) =
  let pending = hover.pending in
  hover.pending <- None;
  Option.iter
    (fun (pending : pending_hover) -> cancel_timer pending.cancel)
    pending

let resolve_source (hover : hover_runtime) ~from_pointer ?until pos side =
  cancel_lookup hover;
  let report exn = report hover.owner "hover tooltip" exn in
  let show tips = if tips <> [] then run_hover_effect hover { tips; until } in
  try
    match hover.source hover.owner pos side with
    | Tooltip.Immediate tips -> show tips
    | Async start -> (
        let pending = { pos; from_pointer; cancel = None; settled = false } in
        hover.pending <- Some pending;
        let done_ result =
          if not pending.settled then (
            pending.settled <- true;
            if Option.exists (fun active -> active == pending) hover.pending
            then (
              hover.pending <- None;
              match result with Ok tips -> show tips | Error exn -> report exn))
        in
        match start done_ with
        | cancel ->
            if Option.exists (fun active -> active == pending) hover.pending
            then pending.cancel <- Some cancel
            else if not pending.settled then cancel ()
        | exception exn -> done_ (Error exn))
  with exn -> report exn

let source_position view pointer =
  match pointer.widget_pos with
  | Some pos -> Some (pos, Tooltip.After)
  | None when not pointer.in_content -> None
  | None ->
      let at = pointer.at in
      Option.bind (pos_at_coords view at) (fun pos ->
          Option.bind (coords_at_pos view pos) (fun box ->
              if at.y < box.top || at.y > box.bottom then None
              else
                let line =
                  State.Text.line_at (Editor_state.doc view.state) pos
                in
                let index = pos - line.from in
                let rtl =
                  Array.find_opt
                    (fun (span : Bidi.span) ->
                      span.from <= index && index <= span.to_)
                    (bidi_spans view line)
                  |> Option.exists (fun span ->
                      Bidi.direction_of_span span = Bidi.Rtl)
                in
                let before = at.x < box.left <> rtl in
                let char_box =
                  coords_for_char view (if before then pos - 1 else pos)
                in
                let default_width =
                  (View_layout.metrics view.layout).char_width
                in
                let width =
                  Option.fold ~none:default_width
                    ~some:(fun (box : View_host.rect) ->
                      max default_width (box.right -. box.left))
                    char_box
                in
                if at.x < box.left -. width || at.x > box.right +. width then
                  None
                else Some (pos, if before then Tooltip.Before else After)))

let start_hover (hover : hover_runtime) =
  cancel_timer hover.restart;
  hover.restart <- None;
  if hover.active then
    Option.iter
      (fun pointer ->
        Option.iter
          (fun (pos, side) -> resolve_source hover ~from_pointer:true pos side)
          (source_position hover.owner pointer))
      hover.last_pointer

let rec check_hover (hover : hover_runtime) =
  hover.wait <- None;
  if (current_hover hover).tips = [] then
    Option.iter
      (fun pointer ->
        let remaining =
          hover.hover_time -. (hover.owner.host.now_ms () -. pointer.time)
        in
        if remaining > 0. then
          hover.wait <-
            Some
              (hover.owner.host.set_timeout ~delay_ms:remaining (fun () ->
                   check_hover hover))
        else start_hover hover)
      hover.last_pointer

let pointer_within (box : View_host.rect) (at : View_host.point) margin =
  at.x >= box.left -. margin
  && at.x <= box.right +. margin
  && at.y >= box.top -. margin
  && at.y <= box.bottom +. margin

let over_hover_range view (at : View_host.point) pos end_ =
  if pos = end_ then pos_at_coords view at = Some pos
  else (
    read_measured view;
    Option.exists
      (fun (layout : View_host.layout) ->
        pointer_within layout.viewport at 0.
        && at.y <= layout.document_origin.y +. content_height view
        && Option.exists
             (fun at -> pos <= at && at <= end_)
             (pos_at_coords ~precise:false view at))
      (View_layout.sample view.layout))

let hover_pointer_event (hover : hover_runtime) event =
  let view = hover.owner in
  let clear () =
    cancel_lookup hover;
    if (current_hover hover).tips <> [] then run_hover_effect hover empty_hover
  in
  let within_tip test =
    match (view.host.tooltip_surface, hover_node view) with
    | Some surface, Some node -> test surface node
    | _ -> false
  in
  let stop_movement () =
    hover.last_pointer <- None;
    cancel_timer hover.wait;
    hover.wait <- None;
    cancel_timer hover.restart;
    hover.restart <- None;
    if Option.exists (fun p -> p.from_pointer) hover.pending then
      cancel_lookup hover
  in
  match event with
  | Tooltip_input.Move { at; in_content; widget_pos } -> (
      hover.last_pointer <-
        Some { at; in_content; widget_pos; time = view.host.now_ms () };
      if Option.is_none hover.wait then
        hover.wait <-
          Some
            (view.host.set_timeout ~delay_ms:hover.hover_time (fun () ->
                 check_hover hover));
      let value = current_hover hover in
      let over pos end_ =
        match widget_pos with
        | Some widget -> pos <= widget && widget <= end_
        | None -> over_hover_range view at pos end_
      in
      let protected =
        Option.is_some value.until
        || within_tip (fun surface node ->
            Option.exists
              (fun box -> pointer_within box at 4.)
              (surface.pointer_rect node))
      in
      match (value.tips, hover.pending) with
      | first :: _, _ when not protected ->
          let end_ = Option.value first.end_ ~default:first.pos in
          if not (over first.pos end_) then clear ()
      | _, Some pending
        when pending.from_pointer && not (over pending.pos pending.pos) ->
          cancel_lookup hover
      | _ -> ())
  | Leave { target; related; toward_editor } ->
      stop_movement ();
      let inside target =
        within_tip (fun surface node ->
            Option.exists (surface.contains node) target)
      in
      if
        Option.is_none (current_hover hover).until
        && not (inside related || (toward_editor && inside target))
      then clear ()

let hover_tooltip ?(hover_time = 300.) ?(hide_on_change = Tooltip.Never)
    ?hide_on source =
  let set_hover = Hover_effect.define () in
  let field_ref = ref None in
  let update value tr =
    let doc_changed = Edit.doc_changed tr in
    let interacted = doc_changed || Option.is_some (Edit.selection tr) in
    let changes = Edit.changes tr in
    let value =
      if value.tips = [] then value
      else if
        (hide_on_change <> Tooltip.Never && interacted)
        || Option.exists (fun until -> until tr) value.until
      then empty_hover
      else if doc_changed || Option.is_some hide_on then
        let tips =
          List.filter_map
            (fun (tip : tooltip) ->
              if Option.exists (fun hide_on -> hide_on tr tip) hide_on then None
              else if not doc_changed then Some tip
              else
                Option.map
                  (fun pos ->
                    {
                      tip with
                      pos;
                      end_ = Option.map (Change.map_pos changes) tip.end_;
                    })
                  (Change.map_pos_tracked changes ~assoc:(-1)
                     ~mode:State.Change_desc.Track_del tip.pos))
            value.tips
        in
        if tips = [] then empty_hover
        else if List.equal ( == ) tips value.tips then value
        else { value with tips }
      else value
    in
    List.fold_left
      (fun value item ->
        match Hover_effect.get set_hover item with
        | Some value -> value
        | None
          when Option.exists (fun field -> closes_hover field item) !field_ref
          ->
            empty_hover
        | None -> value)
      value (Edit.effects tr)
  in
  let field =
    Hover_field.define
      ~create:(fun _ -> empty_hover)
      ~update
      ~provide:(fun field ->
        Facet.from_map hover_tips field (fun value -> value.tips))
      ()
  in
  field_ref := Some field;
  let observe key hover _ event =
    Option.iter (hover_pointer_event hover) (View_event.get key event)
  in
  let spec =
    {
      View_plugin.default_spec with
      update =
        (fun (hover : hover_runtime) update ->
          let transactions = View_update.transactions update in
          let closed =
            List.exists
              (fun tr ->
                List.exists (closes_hover hover.field) (Edit.effects tr))
              transactions
          in
          if closed then (
            cancel_lookup hover;
            cancel_timer hover.wait;
            hover.wait <- None;
            cancel_timer hover.restart;
            hover.restart <- None)
          else if
            View_update.doc_changed update
            || View_update.selection_set update
            || List.exists Edit.reconfigured transactions
          then
            Option.iter
              (fun pending ->
                cancel_lookup hover;
                cancel_timer hover.restart;
                hover.restart <-
                  (if pending.from_pointer then
                     Some
                       (hover.owner.host.set_timeout ~delay_ms:20. (fun () ->
                            start_hover hover))
                   else None))
              hover.pending);
      destroy =
        (fun hover ->
          hover.active <- false;
          cancel_timer hover.wait;
          cancel_timer hover.restart;
          cancel_lookup hover;
          hover.last_pointer <- None);
      event_observers =
        [
          (Tooltip_input.move_name, observe Tooltip_input.move);
          (Tooltip_input.leave_name, observe Tooltip_input.leave);
        ];
    }
  in
  let plugin =
    Plugin.define ~spec (fun owner () ->
        {
          owner;
          field;
          source;
          set_hover;
          hover_time =
            (if Float.is_finite hover_time && hover_time <> 0. then
               max 0. hover_time
             else 300.);
          active = true;
          last_pointer = None;
          wait = None;
          restart = None;
          pending = None;
        })
  in
  {
    field;
    extension =
      State.Extension.group
        [
          Hover_field.extension field;
          Plugin.extension plugin;
          Facet.of_ hover_sources plugin;
          hover_host;
        ];
  }

let hover_extension (hover : hover) = hover.extension

let activate_hover view ?tooltip ?(until = fun _ -> false) ~pos ~side () =
  let sources =
    List.filter_map (plugin view) (Editor_state.facet view.state hover_sources)
  in
  let sources =
    match tooltip with
    | None -> sources
    | Some (tooltip : hover) -> (
        match
          List.find_opt
            (fun (source : hover_runtime) -> source.field == tooltip.field)
            sources
        with
        | None -> sources
        | Some source -> [ source ])
  in
  List.iter
    (fun hover -> resolve_source hover ~from_pointer:false ~until pos side)
    sources
