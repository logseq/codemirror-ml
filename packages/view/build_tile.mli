(** Materialize the logical tiles of one or more rendered windows. *)

val normalize : length:int -> (int * int) list -> (int * int) list
(** Sort windows and join overlapping or adjacent intervals. Invalid coordinates
    raise [Invalid_argument]. *)

val window :
  ?block_wrappers:Tile.Block_wrapper.set list ->
  ?allow_block:(int -> bool) ->
  ?trailing_line:bool ->
  ?composition:int * int * Decoration.t list ->
  doc:Codemirror_ml_state.Text.t ->
  decorations:Decoration.set list ->
  from:int ->
  to_:int ->
  unit ->
  Tile.plan list
(** Build an inclusive-boundary window. The caller supplies decorations in
    precedence order and optionally rejects block effects from source ranks.
    Synthetic [Tile.Break] and [Tile.Buffer] leaves let an editable host
    implement caret behavior without encoding platform nodes in the tree. Set
    [trailing_line] to [false] when [to_] immediately follows a rendered line
    break and the next group owns the line and any points at that boundary.
    [composition] supplies a nonempty single-line span inside the window and its
    live marks from innermost to outermost. *)

val gap : from:int -> to_:int -> Tile.plan list
(** Emit a gap tile when the interval is nonempty. *)

val build :
  ?block_wrappers:Tile.Block_wrapper.set list ->
  ?allow_block:(int -> bool) ->
  doc:Codemirror_ml_state.Text.t ->
  decorations:Decoration.set list ->
  ranges:(int * int) list ->
  unit ->
  Tile.plan list
(** Emit windows plus gap tiles covering unrendered intervals. *)
