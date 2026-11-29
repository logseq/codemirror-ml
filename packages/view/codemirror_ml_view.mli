(** Shared editor view namespace for upstream [@codemirror/view]. *)

module Rectangular_selection : module type of Rectangular_selection
module Input = Input
module Domchange = Domchange
module Keymap = Keymap
module Pointer = Pointer
module Clipboard = Clipboard
module Decoration = Decoration
module Heightmap = Heightmap
module Theme = Theme
module Extension = Extension
module View_attributes = View_attributes
module View_event = View_event
module View_update = View_update
module View_plugin = View_plugin
module Measure = Measure
module Scroll_target = Scroll_target
module Panel = Panel
module Panel_ui = Panel_ui
module Overlay = Overlay
module Tooltip = Tooltip
module Gutter = Gutter
module Editor_gutter = Editor_gutter
module Layer = Layer
module Draw_selection = Draw_selection
module Setup_highlight = Setup_highlight
module Bidi = Bidi
module Cursor = Cursor
module Editor_view = Editor_view
module Setup_pointer = Setup_pointer

(** Host integration and rendering contracts. These expose implementation
    types to adapters that realize the shared view in a platform toolkit. *)
module View_host = View_host
module Scroll_layout = Scroll_layout
module Tile = Tile
module Doc_view = Doc_view
module View_state = View_state
