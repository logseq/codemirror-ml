(** Pure policy for custom selection and cursor layers. *)

type config = {
  cursor_blink_rate : int;
  draw_range_cursor : bool;
  ios_selection_handles : bool;
}

val extension :
  ?cursor_blink_rate:int ->
  ?draw_range_cursor:bool ->
  ?ios_selection_handles:bool ->
  unit ->
  Codemirror_ml_state.Extension.t
(** Enable custom selection drawing and contribute configuration values. The
    blink rate is in milliseconds, with zero disabling blinking. *)

val config : Codemirror_ml_state.Editor_state.t -> config
val enabled : Codemirror_ml_state.Editor_state.t -> bool
val cursor_order : Layer.order_key
val background_order : Layer.order_key

type blink = Initial | Blink | Blink_again

val next_blink : selection_transaction:bool -> blink -> blink

val cursor_changed :
  doc_changed:bool -> selection_set:bool -> config_changed:bool -> bool

val selection_changed :
  doc_changed:bool ->
  selection_set:bool ->
  viewport_changed:bool ->
  config_changed:bool ->
  bool

val cursors :
  ios:bool ->
  config ->
  Layer.geometry ->
  Codemirror_ml_state.Editor_selection.t ->
  Layer.rectangle list

val backgrounds :
  ios:bool ->
  config ->
  Layer.geometry ->
  Codemirror_ml_state.Editor_selection.t ->
  Layer.rectangle list
