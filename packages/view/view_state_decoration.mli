open Codemirror_ml_state

val height_changes :
  old_sets:Decoration.set list ->
  new_sets:Decoration.set list ->
  Change_desc.t ->
  Heightmap.changed_range list

val visible_spans :
  Decoration.set list -> from:int -> to_:int -> (int * int) list
