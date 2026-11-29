(** Opt-in pointer extensions used by CodeMirror's basic setup. *)

val rectangular_selection : unit -> Codemirror_ml_state.Extension.t
(** Alt-primary mouse drag selects a range per document line. *)

val crosshair_cursor : unit -> Codemirror_ml_state.Extension.t
(** Alt temporarily switches the editor content pointer to a crosshair. *)

val drop_cursor : unit -> Codemirror_ml_state.Extension.t
(** Show a caret at the current drop position during a host drag. *)
