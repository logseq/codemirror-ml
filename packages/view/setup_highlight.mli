(** Default highlighting extensions for CodeMirror's setup presets. *)

val highlight_special_chars : unit -> Codemirror_ml_state.Extension.t
(** Replace visible control characters with labeled display glyphs. Tabs remain
    in the text flow for the host's normal tab-stop layout. *)

val highlight_active_line : unit -> Codemirror_ml_state.Extension.t
(** Add [cm-activeLine] to each visual line containing a selection head. *)
