(** Portable text gutter registrations, rendered by the editor host. *)

module State = Codemirror_ml_state

type marker = { text : string; title : string }

type config = {
  class_name : string;
  marker : Editor_view.t -> Heightmap.block_info -> marker option;
  marker_change : Editor_view.update -> bool;
  spacer : (Editor_view.t -> marker) option;
  on_click : (Editor_view.t -> Heightmap.block_info -> bool) option;
}

type source = ..
type source += Line_numbers | Text of config

val sources : (source, source list) State.Facet.t
val active_line : (bool, bool) State.Facet.t

val gutter : config -> State.Extension.t
val line_numbers : unit -> State.Extension.t
val highlight_active_line : unit -> State.Extension.t
val line_number_config : config
