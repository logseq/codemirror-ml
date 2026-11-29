(** Browser host capabilities for the Melange editor. *)

val wall_clock_ms : unit -> float
(** Unix epoch milliseconds for the State transaction clock. *)

module Utf16 = Utf16
module Dom = Dom
module Selection = Selection
module Geometry = Geometry
module Input = Input
module Dom_observer = Dom_observer
module Edit_context = Edit_context
module Editor_edit_context = Editor_edit_context
module Editor_mobile = Editor_mobile
module Style_mod_dom = Style_mod_dom
module Editor_host = Editor_host
module Editor_panel = Editor_panel
module Editor_gutter = Editor_gutter
module Editor_render = Editor_render
module Editor_transfer = Editor_transfer
module Dom_reader = Dom_reader
module Editor_layer = Editor_layer
module Editor_layer_geometry = Editor_layer_geometry
