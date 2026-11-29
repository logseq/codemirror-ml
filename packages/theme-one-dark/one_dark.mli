(** The pinned [@codemirror/theme-one-dark] palette and styles. *)

type palette = {
  chalky : Style_mod.Style_spec.Color.t;
  coral : Style_mod.Style_spec.Color.t;
  cyan : Style_mod.Style_spec.Color.t;
  invalid : Style_mod.Style_spec.Color.t;
  ivory : Style_mod.Style_spec.Color.t;
  stone : Style_mod.Style_spec.Color.t;
  malibu : Style_mod.Style_spec.Color.t;
  sage : Style_mod.Style_spec.Color.t;
  whiskey : Style_mod.Style_spec.Color.t;
  violet : Style_mod.Style_spec.Color.t;
  dark_background : Style_mod.Style_spec.Color.t;
  highlight_background : Style_mod.Style_spec.Color.t;
  background : Style_mod.Style_spec.Color.t;
  tooltip_background : Style_mod.Style_spec.Color.t;
  selection : Style_mod.Style_spec.Color.t;
  cursor : Style_mod.Style_spec.Color.t;
}

val color : palette
val one_dark_theme : Codemirror_ml_view.Theme.t

val one_dark_highlight_style :
  Codemirror_ml_language.Highlight.Highlight_style.t

type extension =
  | Editor_theme of Codemirror_ml_view.Theme.t
  | Syntax_highlighting of Codemirror_ml_language.Highlight.Highlight_style.t

val one_dark : extension list
(** The editor theme followed by the unscoped primary syntax highlighting style.
    Adapters can install these into the editor's extension system. *)
