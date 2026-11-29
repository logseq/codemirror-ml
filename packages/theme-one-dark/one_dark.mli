(** The pinned [@codemirror/theme-one-dark] palette and styles. *)

type palette = {
  chalky : Codemirror_ml_style_mod.Style_spec.Color.t;
  coral : Codemirror_ml_style_mod.Style_spec.Color.t;
  cyan : Codemirror_ml_style_mod.Style_spec.Color.t;
  invalid : Codemirror_ml_style_mod.Style_spec.Color.t;
  ivory : Codemirror_ml_style_mod.Style_spec.Color.t;
  stone : Codemirror_ml_style_mod.Style_spec.Color.t;
  malibu : Codemirror_ml_style_mod.Style_spec.Color.t;
  sage : Codemirror_ml_style_mod.Style_spec.Color.t;
  whiskey : Codemirror_ml_style_mod.Style_spec.Color.t;
  violet : Codemirror_ml_style_mod.Style_spec.Color.t;
  dark_background : Codemirror_ml_style_mod.Style_spec.Color.t;
  highlight_background : Codemirror_ml_style_mod.Style_spec.Color.t;
  background : Codemirror_ml_style_mod.Style_spec.Color.t;
  tooltip_background : Codemirror_ml_style_mod.Style_spec.Color.t;
  selection : Codemirror_ml_style_mod.Style_spec.Color.t;
  cursor : Codemirror_ml_style_mod.Style_spec.Color.t;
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
