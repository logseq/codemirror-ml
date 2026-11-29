(** Block spacers used to align two merge editors. *)

module View = Codemirror_ml_view
module State = Codemirror_ml_state

val extension : State.Extension.t
val adjusted : State.Transaction.t -> bool

val update :
  a:View.Editor_view.t ->
  b:View.Editor_view.t ->
  document_top_a:float ->
  document_top_b:float ->
  Chunk.t list ->
  unit
