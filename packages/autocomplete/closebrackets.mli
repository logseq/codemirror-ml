(** Contextual insertion, skipping, and deletion of bracket pairs. *)

type config = Codemirror_ml_language.Language.Data.close_brackets = {
  brackets : Codemirror_ml_state.Utf16.t list option;
      (** Opening brackets, including optional triple quotes. Defaults to
          parentheses, square and curly brackets, and single and double quotes.
      *)
  before : Codemirror_ml_state.Utf16.t option;
      (** Additional code points before which an empty selection is paired.
          Whitespace is always allowed. Defaults to right parentheses, square
          and curly brackets, colon, semicolon, and greater-than. *)
  string_prefixes : Codemirror_ml_state.Utf16.t list option;
      (** Prefixes to recognize as part of string syntax. Defaults to none. *)
}

val language_data : config Codemirror_ml_state.Editor_state.Language_data.key

val close_brackets : unit -> Codemirror_ml_state.Extension.t
(** Install pair tracking and a handler for the view's ordinary text-input event
    at the main selection. Add [close_brackets_keymap] separately to enable
    paired Backspace. *)

val insert_bracket :
  Codemirror_ml_state.Editor_state.t ->
  Codemirror_ml_state.Utf16.t ->
  Codemirror_ml_state.Transaction.t option
(** Compute the custom typed-bracket transaction, when applicable. *)

val delete_bracket_pair : Codemirror_ml_state.Editor_state.command
val close_brackets_keymap : Codemirror_ml_view.Keymap.state_binding list

val closed_bracket_at : Codemirror_ml_state.Editor_state.t -> int -> bool
(** Whether the extension is tracking a generated closing bracket at this UTF-16
    position. *)
