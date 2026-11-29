open Codemirror_ml_state
open Lezer_common

type range = Range.t = { from : int; to_ : int }
(** A half-open range of UTF-16 document positions. *)

type service = Editor_state.t -> int -> int -> range option
(** Called with the line start and end in document coordinates. *)

val fold_service : (service, service list) Facet.t
(** Register providers queried in facet precedence order. *)

type node_folder = Syntax_node.t -> Editor_state.t -> range option

val fold_node_prop : (Node_prop.type_scope, node_folder) Node_prop.t
(** Associate a fold range provider with a Lezer node type. *)

val fold_inside : Syntax_node.t -> range option
(** Fold the gap between the first and last child. If the last child is an
    error, extend the fold to the end of the parent. *)

val foldable :
  ?tree:Tree.t ->
  Editor_state.t ->
  line_start:int ->
  line_end:int ->
  range option
(** Return the first service result or a syntax fold covering the line end. The
    optional tree overrides the editor's potentially incomplete syntax tree
    snapshot. *)

val fold_effect : range State_effect.key
(** Add a fold for a nonempty range in the transaction's resulting document. *)

val unfold_effect : range State_effect.key
(** Remove folds with exactly these endpoints. *)

val fold_state : unit Range_set.t State_field.t
(** Persistent non-inclusive folds. The field serializes as alternating start
    and end positions. Invalid JSON raises [Invalid_argument]. *)

val folded_ranges : Editor_state.t -> unit Range_set.t
(** Return the field value, or the empty set if the field is absent. *)
