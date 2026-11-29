(** A transaction batch and the view changes it caused. *)

type flags = {
  focus : bool;
  height : bool;
  viewport : bool;
  viewport_moved : bool;
  geometry : bool;
}

val no_flags : flags
val union : flags -> flags -> flags

type 'view t

val create :
  view:'view ->
  start_state:Codemirror_ml_state.Editor_state.t ->
  state:Codemirror_ml_state.Editor_state.t ->
  transactions:Codemirror_ml_state.Transaction.t list ->
  changes:Codemirror_ml_state.Change_set.t ->
  flags:flags ->
  'view t

val view : 'view t -> 'view
val start_state : 'view t -> Codemirror_ml_state.Editor_state.t
val state : 'view t -> Codemirror_ml_state.Editor_state.t
val transactions : 'view t -> Codemirror_ml_state.Transaction.t list
val changes : 'view t -> Codemirror_ml_state.Change_set.t
val doc_changed : 'view t -> bool
val selection_set : 'view t -> bool
val focus_changed : 'view t -> bool
val height_changed : 'view t -> bool
val viewport_changed : 'view t -> bool
val viewport_moved : 'view t -> bool
val geometry_changed : 'view t -> bool
val is_empty : 'view t -> bool
