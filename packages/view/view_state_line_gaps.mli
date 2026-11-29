open Codemirror_ml_state

type t = {
  from : int;
  to_ : int;
  size : float;
  display_size : float;
  vertical : bool;
}

type context = {
  decorations : Decoration.set list;
  selection : Selection_range.t;
  scroll_head : int option;
  left : float;
  right : float;
  visible_top : float;
  visible_bottom : float;
  wrapping : bool;
  left_to_right : bool;
  line_height : float;
  line_length : float;
  char_width : float;
  visual_line_start : int -> int option;
}

val map : t list -> Change_desc.t -> t list
val ensure : context -> current:t list -> Heightmap.block_info list -> t list
val decorations : scale_x:float -> scale_y:float -> t list -> Decoration.set
val widget : Decoration.Widget.t -> (float * bool) option
