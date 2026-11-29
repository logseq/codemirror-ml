(** Browser keyboard normalization for EditorView keymaps. *)

type t

val detect : Dom.window option -> t
val platform : t -> Codemirror_ml_view.Keymap.platform
val normalize : t -> [ `Keyboard ] Input.event -> Codemirror_ml_view.Keymap.event
val apply : Codemirror_ml_view.Keymap.dispatch_result -> [ `Keyboard ] Input.event -> unit
