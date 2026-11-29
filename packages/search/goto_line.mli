(** The CodeMirror goto-line dialog. *)

val goto_line : Codemirror_ml_view.Editor_view.command
(** Open the goto-line dialog or select its text if it is already open. The
    address accepts absolute lines, signed relative lines, percentages, and
    optional zero-based UTF-16 columns. *)
