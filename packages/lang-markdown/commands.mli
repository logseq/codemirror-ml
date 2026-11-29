(** Stateful Markdown editing commands over the active Common syntax tree. The
    language argument identifies Markdown by its language-data facet, so
    commands also work in nested Markdown regions and can defer to mounted
    languages within Markdown. *)

val insert_newline_continue_markup_command :
  language:Codemirror_ml_language.Language.t ->
  ?non_tight_lists:bool ->
  unit ->
  Codemirror_ml_state.Editor_state.command
(** Continue list and quote markup at cursor selections. Set [non_tight_lists]
    to [false] to exit a tight list from a blank second item. *)

val insert_newline_continue_markup :
  language:Codemirror_ml_language.Language.t ->
  Codemirror_ml_state.Editor_state.command

val delete_markup_backward :
  language:Codemirror_ml_language.Language.t ->
  Codemirror_ml_state.Editor_state.command
(** Delete one level of markup or replace a list marker with indentation. *)

val markdown_keymap :
  language:Codemirror_ml_language.Language.t ->
  Codemirror_ml_view.Keymap.state_binding list
(** Enter continues markup. Backspace deletes it. Each binding falls through
    when the command does not apply. *)
