(** Editor commands and default presentation for code folding. *)

val fold_gutter : unit -> Codemirror_ml_state.Extension.t
(** Register the default fold gutter and install code folding. *)

val fold_keymap : Codemirror_ml_view.Keymap.state_binding list
(** Bind fold and unfold for selected lines and all top-level ranges. Commands
    enable folding on demand. *)
