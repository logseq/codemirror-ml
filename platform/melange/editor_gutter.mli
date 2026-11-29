(** Browser realization of the viewport gutter in CodeMirror View 6.44.2. Gutter
    extensions contribute ordered columns before or after the content. The
    retained browser host supplies the DOM root and scroller. Compartments can
    add, remove or reorder columns while the editor is mounted.

    Rows follow the main viewport's text and marked block widgets, using the
    measured content padding, vertical scale and gaps. DOM rows are reused by
    ordinal within a column. Equal markers retain their nodes, and removed
    markers release their nodes, including spacers during column teardown.

    Events delivered by a row use its vertical midpoint to find the line. Events
    on a column use the pointer height when supplied. Returning [true] prevents
    the event default. Fixed gutters use logical inline edges and contribute
    their covered margins to editor scroll targets. *)

module View = Codemirror_ml_view
module State = Codemirror_ml_state

type content = {
  key : string option;
  mount : View.Editor_view.t -> Dom.document -> Dom.node;
  destroy : Dom.node -> unit;
}
(** A mount must produce a fresh node for each appearance. A marker kind can use
    [key] alongside the element class to compare equivalent appearances. *)

type marker = content View.Gutter.value
type marker_set = content View.Gutter.marker State.Range_set.t
type side = Before | After
type handler

type widget_marker =
  View.Editor_view.t ->
  View.Decoration.Widget.t ->
  View.Heightmap.block_info ->
  marker option

val on :
  ?client_y:('kind Input.event -> float) ->
  'kind Input.name ->
  (View.Editor_view.t -> View.Heightmap.block_info -> 'kind Input.event -> bool) ->
  handler

type config = {
  class_name : string;
  side : side;
  render_empty_elements : bool;
  markers : View.Editor_view.t -> marker_set list;
  line_marker :
    View.Editor_view.t ->
    View.Heightmap.block_info ->
    marker list ->
    marker option;
  widget_marker : widget_marker;
  line_marker_change : View.Editor_view.update -> bool;
  initial_spacer : (View.Editor_view.t -> marker) option;
  update_spacer : marker -> View.Editor_view.update -> marker;
  event_handlers : handler list;
}

val default_config : config
val gutter : config -> State.Extension.t
val gutter_if :
  deps:State.Facet.dep list ->
  enabled:(State.Editor_state.t -> bool) ->
  config ->
  State.Extension.t
(** Include a gutter column when its state predicate holds. Supply every facet
    or field read by [enabled] as a dependency. *)

val gutters : fixed:bool -> State.Extension.t

val line_classes : (marker_set, marker_set list) State.Facet.t
(** Class markers for text rows in each configured gutter. *)

val widget_classes : (widget_marker, widget_marker list) State.Facet.t
(** Class markers for widget rows in each configured gutter. *)

val line_numbers : State.Extension.t
(** Default decimal line numbers with a width spacer and support for a custom
    marker in place of a number. The generic [gutter] accepts custom formats. *)

val line_number_markers : (marker_set, marker_set list) State.Facet.t
val highlight_active_line : State.Extension.t

type host

val host :
  root:Dom.root ->
  scroller:Dom.element ->
  content:Dom.element ->
  ?nonce:Js.String.t ->
  unit ->
  host

val attach : host -> View.Editor_view.t -> unit
val covered : host -> Dom.node View.Scroll_layout.covered list

val release : host -> unit
(** Adapter hooks used by [Editor_host.bind_retained]. *)
