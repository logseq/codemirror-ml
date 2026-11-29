(** Revisioned native text service for a single retained EditorView. *)

type t

val create : unit -> t

val sync : t -> 'node Input.t -> Codemirror_ml_state.Editor_state.t -> unit
(** Publish the current revision, selection and bounded surrounding text after
    rendering. Positions are absolute UTF-16 offsets. Structural breaks occupy
    one code unit. Large selections keep context around the head. *)

val handle :
  t -> 'node Input.t -> Codemirror_ml_view.Editor_view.t -> Input.event -> bool
(** Handle an unconsumed composition, text edit or selection proposal against
    the last published document revision. Returns [true] when handled. Valid
    composition events update the view's composing flag here. *)

val clear : t -> 'node Input.t -> unit
(** Release the published snapshot and invalidate its revision on teardown. *)
