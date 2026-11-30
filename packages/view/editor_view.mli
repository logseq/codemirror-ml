(** Backend-neutral editor state, extension and render lifecycle. *)

module State = Codemirror_ml_state

type t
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

type atomic_ranges = Cursor.atomic_ranges =
  | Atomic_ranges : 'a State.Range_set.t -> atomic_ranges

type update_error = Update_in_progress | Transaction_start_mismatch of int

val update_listener : (update -> unit, (update -> unit) list) State.Facet.t
val exception_sink : (exn -> unit, (exn -> unit) list) State.Facet.t
val announce : State.Utf16.t State.State_effect.key
val history_input : [ `Undo | `Redo ] View_event.key
(** Hosts add the typed history intent to a [beforeinput] event. *)

val panels : (t -> Panel_ui.t option, (t -> Panel_ui.t option) list) State.Facet.t
val panel_mount_focus :
  (string * Panel_ui.focus, (string * Panel_ui.focus) list) State.Facet.t
(** Focus requests by panel ID, applied on mount before update listeners. *)

val style_modules : (Style_mod.t, Style_mod.t list) State.Facet.t
val current_panels : t -> Panel_ui.t list
val panel_has_focus : ?field:string -> t -> string -> bool
val focus_panel : t -> string -> Panel_ui.focus -> unit
val keymap : (key_binding list, Keymap.state_keymaps) State.Facet.t

val key_binding :
  ?key:Keymap.shortcut ->
  ?mac:Keymap.shortcut ->
  ?windows:Keymap.shortcut ->
  ?linux:Keymap.shortcut ->
  ?run:command ->
  ?shift:command ->
  ?any:(t -> Keymap.event -> Keymap.command_outcome) ->
  ?scopes:Keymap.scope list ->
  ?prevent_default:bool ->
  ?stop_propagation:bool ->
  unit -> key_binding

val run_scope_handlers : ?scope:Keymap.scope -> t -> Keymap.event -> Keymap.dispatch_result
val handle_keydown : t -> Keymap.event -> Keymap.dispatch_result

val focus_change_effect :
  ( State.Editor_state.t -> bool -> State.State_effect.t option,
    (State.Editor_state.t -> bool -> State.State_effect.t option) list )
  State.Facet.t

val editor_attributes : (attributes, attributes list) State.Facet.t
val content_attributes : (attributes, attributes list) State.Facet.t
val overlays : (t -> Overlay.t list, (t -> Overlay.t list) list) State.Facet.t
val decorations : (decoration_source, decoration_source list) State.Facet.t

val outer_decorations :
  (decoration_source, decoration_source list) State.Facet.t

val block_wrappers :
  (block_wrapper_source, block_wrapper_source list) State.Facet.t

val bidi_isolated_ranges :
  (decoration_source, decoration_source list) State.Facet.t

val per_line_text_direction : (bool, bool) State.Facet.t

val atomic_ranges :
  (t -> atomic_ranges, (t -> atomic_ranges) list) State.Facet.t

val scroll_handler :
  ( t -> Scroll_target.t -> bool,
    (t -> Scroll_target.t -> bool) list )
  State.Facet.t

val editable : (bool, bool) State.Facet.t
val rectangular_selection : (bool, bool) State.Facet.t
val rectangular_selection_enabled : t -> bool
(** Host input adapters can use this to leave ordinary mouse input to the toolkit. *)
val cursor_scroll_margin : (View_host.point, View_host.point) State.Facet.t
val line_wrapping : State.Extension.t

val style_module : (Style_mod.t, Style_mod.t list) State.Facet.t
(** Style modules to mount at the editor root, in extension precedence order. *)

val dark_theme : (bool, bool) State.Facet.t
val theme_classes : t -> string

val theme :
  ?dark:bool ->
  Style_mod.spec ->
  (State.Extension.t, Theme.compile_error) result
(** Compile and scope a stylesheet to editors using the returned extension. *)

val base_theme :
  Style_mod.spec -> (State.Extension.t, Theme.compile_error) result
(** Compile a stylesheet with lowest extension precedence and support for
    [&light] and [&dark] selectors. *)

module Plugin : sig
  type ('arg, 'value) t

  val define :
    ?spec:(view, 'value) View_plugin.spec ->
    ?decorations:('value -> Decoration.set) ->
    ?provide:(('arg, 'value) t -> State.Extension.t) ->
    (view -> 'arg -> 'value) ->
    ('arg, 'value) t

  val of_ : ('arg, 'value) t -> 'arg -> State.Extension.t
  val extension : (unit, 'value) t -> State.Extension.t
end

val plugin : t -> ('arg, 'value) Plugin.t -> 'value option

val attach_host_plugin :
  t -> (t, 'arg, 'value) View_plugin.t -> 'arg -> (unit, update_error) result
(** Register a typed instance owned by the host. This attaches immediately and
    participates in subsequent updates. State replacement disposes and recreates
    the instance, retaining its host argument. Repeated attachment of the same
    plugin identity retains the first registration. *)

val report_exception : t -> string -> exn -> unit
(** Deliver a failure from an isolated host callback to the view's exception
    sink. *)

val event_handlers :
  (string * (t -> View_event.t -> bool)) list -> State.Extension.t

val event_observers :
  (string * (t -> View_event.t -> unit)) list -> State.Extension.t

val handle_event : t -> View_event.t -> bool
(** Runs observers, then handlers. Returns whether the event default is
    prevented. Browser event transport and native intent delivery live in hosts.
*)

val create :
  ?state:State.Editor_state.t ->
  ?doc:State.Change_set.insert ->
  ?selection:State.Editor_selection.t ->
  ?extensions:State.Extension.t ->
  ?scroll_to:State.State_effect.t ->
  ?dispatch_transactions:
    (State.Transaction.t list -> t -> (unit, update_error) result) ->
  ?report_exception:(string -> exn -> unit) ->
  ?host:View_host.t ->
  unit ->
  t

val state : t -> State.Editor_state.t
val update : t -> State.Transaction.t list -> (unit, update_error) result
val dispatch : t -> State.Transaction.t -> (unit, update_error) result

val dispatch_transactions :
  t -> State.Transaction.t list -> (unit, update_error) result

val dispatch_specs :
  t -> State.Transaction.spec list -> (unit, update_error) result

val set_state : t -> State.Editor_state.t -> (unit, update_error) result
val destroy : t -> (unit, update_error) result
val destroyed : t -> bool
val now_ms : t -> float
val overlay_rect : t -> id:string -> View_host.rect option
val compare_text : t -> (int array -> int array -> int) option
val log_exception : t -> string -> exn -> unit
val has_overlay_focus : t -> bool
val keyboard_platform : t -> Keymap.platform
val set_timeout : t -> delay_ms:float -> (unit -> unit) -> (unit -> unit)
val defer : t -> (unit -> unit) -> unit
val viewport : t -> View_host.range
val visible_ranges : t -> View_host.range list
val render_ranges : t -> View_host.range list
val in_view : t -> bool
val line_block_at : t -> int -> View_state.block_info
val line_block_at_height : t -> float -> View_state.block_info

val element_at_height : t -> float -> View_state.block_info
(** Find a text or widget block at the given Y offset from [document_top].
    Wrapper padding may appear as a zero-length widget block. *)

val document_top : t -> float
(** The viewport-relative Y coordinate of the document origin. *)

val viewport_line_blocks : t -> View_state.block_info list
val content_height : t -> float

val document_padding_top : t -> float
(** The top padding in scaled viewport pixels, matching the units of block
    heights. *)

val scale_y : t -> float
(** The number of scaled viewport pixels per vertical layout unit. *)

val has_focus : t -> bool
val last_focus_time : t -> float option
val focus : t -> unit
val composing : t -> bool
val set_composing : t -> bool -> unit

type 'view input_update = Published of 'view View_update.t | Reset

val observe_input_updates : t -> (t input_update -> unit) -> unit
(** Install the input host callback. Called after the new state has been
    installed and before rendering. The callback must not dispatch. *)

type input_result =
  | Applied
  | Handled
  | Unchanged
  | Restore
      (** [Restore] asks the host to reconcile a read-only or rejected DOM edit.
          [Handled] indicates that an input handler took ownership. *)

val input_handler :
  ( t -> Domchange.edit -> default:(unit -> State.Transaction.t) -> bool,
    (t -> Domchange.edit -> default:(unit -> State.Transaction.t) -> bool) list
  )
  State.Facet.t

val input_started : t -> bool
val input_ready : t -> bool
val begin_composition : t -> unit

val end_composition :
  t -> pending_changes:bool -> android_chrome:bool -> Input.directive list

val abort_composition : t -> unit
val end_direct_composition : t -> unit

val route_input_key :
  t -> safari_desktop:bool -> synthetic:bool -> Input.key_route

val observe_selection_origin : t -> Domchange.selection_origin -> unit
val observe_input_selection : t -> State.Selection_range.t -> input_result

val run_input_handlers :
  t -> Domchange.edit -> default:(unit -> State.Transaction.t) -> bool
(** Offer an input change to the view's registered handlers. A handler that
    claims the change takes responsibility for dispatching any transaction. *)

val apply_input_edit :
  t ->
  new_main:State.Selection_range.t option ->
  composition_span_after:Input.bounds option ->
  Domchange.edit ->
  input_result
(** Apply an observation in current document coordinates. [new_main] and
    [composition_span_after] use post-edit coordinates. *)

val run_pointer :
  ?alt:bool ->
  t ->
  platform:Pointer.platform ->
  layout:Pointer.layout ->
  Pointer.event ->
  bool
(** Feed a normalized pointer event. The result requests default prevention. *)

val pointer_active : t -> bool
val pointer_scroll : t -> Pointer.scroll_delta

val measure_drop_cursor : t -> int -> View_host.rect option
val draw_drop_cursor : t -> View_host.drop_cursor option -> unit
val scroll_target : t -> Scroll_target.t option

val scroll_into_view :
  ?y:Scroll_target.strategy ->
  ?x:Scroll_target.strategy ->
  ?y_margin:float ->
  ?x_margin:float ->
  State.Selection_range.t ->
  State.State_effect.t

val take_scroll_target : t -> Scroll_target.t option

val set_tab_focus_mode :
  t -> [ `Toggle | `Set of bool | `For_ms of float ] -> unit

val tab_focus_mode : t -> bool
val route_tab_key : t -> tab:bool -> escape:bool -> modifier:bool -> bool
val request_measure : ?request:(t, 'value) Measure.request -> t -> unit
val measure : t -> unit
val coords_at_pos : ?assoc:int -> t -> int -> View_host.rect option
val coords_for_char : t -> int -> View_host.rect option

val pos_and_side_at_coords :
  ?precise:bool -> t -> View_host.point -> View_host.hit option

val pos_at_coords : ?precise:bool -> t -> View_host.point -> int option
val text_direction : t -> Bidi.direction

val layout_scale : t -> View_host.point
(** The scale reported by the most recent successful host layout sample. *)

val text_direction_at : t -> int -> Bidi.direction

val measured_bidi_order :
  t -> int -> State.Text.line_bounds * Bidi.direction * Bidi.span array
(** The base direction and visual spans for a host geometry read. Uses the
    current layout and reads per-line direction without flushing a frame. Lines
    over the bidi length limit do not need to be materialized. *)

val bidi_spans : t -> State.Text.line -> Bidi.span array

val move_by_char :
  ?by:(State.Utf16.t -> State.Utf16.t -> bool) ->
  t ->
  start:State.Selection_range.t ->
  forward:bool ->
  State.Selection_range.t

val move_by_group :
  t -> start:State.Selection_range.t -> forward:bool -> State.Selection_range.t

val move_to_line_boundary :
  ?include_wrap:bool ->
  t ->
  start:State.Selection_range.t ->
  forward:bool ->
  State.Selection_range.t
(** The next wrap boundary, or the start or end of the current line block. Set
    [include_wrap] to false to always use the block boundary. *)

val move_vertically :
  ?distance:float ->
  t ->
  start:State.Selection_range.t ->
  forward:bool ->
  State.Selection_range.t
(** Move by a visual line or by the given client-pixel distance, retaining the
    horizontal pixel goal across repeated movements. *)

val skip_atomic_for_deletion : t -> forward:bool -> int -> int
(** Expand a deletion endpoint across overlapping atomic ranges. *)

val default_line_height : t -> float
val wrapping : t -> bool
val motion_geometry : t -> View_host.motion_geometry
val word_boundaries : t -> State.Utf16.t -> int list option

type scroll_margins = { top : float; bottom : float }

val scroll_margins :
  (t -> scroll_margins option, (t -> scroll_margins option) list) State.Facet.t
type tooltip = t Tooltip.t
(** Tooltip extensions. The host owns the nodes, timers, and client geometry. *)

type hover

val show_tooltip : (tooltip option, tooltip option list) State.Facet.t
val tooltips : t Tooltip.config -> State.Extension.t

val hover_tooltip :
  ?hover_time:float ->
  ?hide_on_change:Tooltip.hide_on_change ->
  ?hide_on:(State.Transaction.t -> tooltip -> bool) ->
  (t -> int -> Tooltip.side -> t Tooltip.hover_result) ->
  hover

val hover_extension : hover -> State.Extension.t
val hover_active : hover -> State.Editor_state.t -> tooltip list
val has_hover_tooltips : State.Editor_state.t -> bool
val close_hover_tooltips : State.State_effect.t
val close_hover_tooltip : hover -> State.State_effect.t

val activate_hover :
  t ->
  ?tooltip:hover ->
  ?until:(State.Transaction.t -> bool) ->
  pos:int ->
  side:Tooltip.side ->
  unit ->
  unit
(** Activate one or all sources at a UTF-16 position. These tooltips remain open
    during pointer movement, until explicitly closed or [until] is true. *)

val get_tooltip : t -> tooltip -> t Tooltip.contents option
val reposition_tooltips : t -> unit
