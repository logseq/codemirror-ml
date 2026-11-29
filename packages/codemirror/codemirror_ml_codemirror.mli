(** Preset editor configurations from the [codemirror] package, version 6.0.2. *)

module Editor_view = Codemirror_ml_view.Editor_view

val basic_setup : Codemirror_ml_state.Extension.t
(** The standard set of editing, navigation, and presentation extensions.
    Include a language extension to enable language-specific features. *)

val minimal_setup : Codemirror_ml_state.Extension.t
(** History, default and history bindings, special-character highlighting,
    custom selection drawing, and the default fallback syntax highlighting. *)
