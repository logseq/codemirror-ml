(** Editor extensions for syntax highlighting and bracket matching. *)

val syntax_highlighting :
  ?fallback:bool ->
  ?scope:(Lezer_common.Node_type.t -> bool) ->
  Highlight.Highlight_style.t ->
  Codemirror_ml_state.Extension.t
(** Register a style and install its generated stylesheet. [scope] tests the top
    node type of each language. Primary styles compose in precedence order. The
    first fallback is active only when there are no active primary styles. *)

val syntax_highlighting_lezer :
  ?fallback:bool ->
  Codemirror_ml_lezer_highlight.Highlight.Highlighter.t ->
  Codemirror_ml_state.Extension.t
(** Register a Lezer highlighter whose class names are styled by the caller. *)

val highlighting_for :
  ?scope:Lezer_common.Node_type.t ->
  Codemirror_ml_state.Editor_state.t ->
  Codemirror_ml_lezer_highlight.Highlight.Tag.t list ->
  string option
(** Classes for the given tags from active highlighters. A scoped highlighter
    requires a supplied scope. *)

val default_highlighting : unit -> Codemirror_ml_state.Extension.t
(** Install the standard CodeMirror style as a fallback. *)

val bracket_matching : unit -> Codemirror_ml_state.Extension.t
(** Highlight matched or unmatched brackets adjacent to empty selections. *)
