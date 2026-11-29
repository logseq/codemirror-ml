(** Backend-neutral editor state, extension and render lifecycle. *)

module State = Codemirror_ml_state

type t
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

type atomic_ranges = Cursor.atomic_ranges =
  | Atomic_ranges : 'a State.Range_set.t -> atomic_ranges

type update_error = Update_in_progress | Transaction_start_mismatch of int

val update_listener : (update -> unit, (update -> unit) list) State.Facet.t
val exception_sink : (exn -> unit, (exn -> unit) list) State.Facet.t

val focus_change_effect :
  ( State.Editor_state.t -> bool -> State.State_effect.t option,
    (State.Editor_state.t -> bool -> State.State_effect.t option) list )
  State.Facet.t

val editor_attributes : (attributes, attributes list) State.Facet.t
val content_attributes : (attributes, attributes list) State.Facet.t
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
val cursor_scroll_margin : (View_host.point, View_host.point) State.Facet.t
val line_wrapping : State.Extension.t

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
val viewport : t -> View_host.range
val visible_ranges : t -> View_host.range list
val render_ranges : t -> View_host.range list
val in_view : t -> bool
val line_block_at : t -> int -> View_state.block_info
val line_block_at_height : t -> float -> View_state.block_info
val viewport_line_blocks : t -> View_state.block_info list
val content_height : t -> float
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

val run_input_key :
  t ->
  platform:Keymap.platform ->
  context:Keymap.context ->
  Keymap.event ->
  Keymap.dispatch_result

val observe_selection_origin : t -> Domchange.selection_origin -> unit
val observe_input_selection : t -> State.Selection_range.t -> input_result

val apply_input_edit :
  t ->
  new_main:State.Selection_range.t option ->
  composition_span_after:Input.bounds option ->
  Domchange.edit ->
  input_result
(** Apply an observation in current document coordinates. [new_main] and
    [composition_span_after] use post-edit coordinates. *)

val run_pointer :
  t ->
  platform:Pointer.platform ->
  layout:Pointer.layout ->
  Pointer.event ->
  bool
(** Feed a normalized pointer event. The result requests default prevention. *)

val pointer_active : t -> bool
val pointer_scroll : t -> Pointer.scroll_delta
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
val text_direction_at : t -> int -> Bidi.direction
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
  t -> start:State.Selection_range.t -> forward:bool -> State.Selection_range.t
(** The start or end of a logical line block. *)
