(** Base Merge styles. A browser EditorView mounts these style modules when the
    merge extensions are active. *)

val base : Codemirror_ml_state.Extension.t
val external_ : Codemirror_ml_state.Extension.t

val dark : Codemirror_ml_state.Extension.t
(** Select the dark Merge colors on an editor with a dark host theme. *)
