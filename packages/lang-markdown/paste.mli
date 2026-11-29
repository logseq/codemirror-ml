(** Markdown paste policy shared by editor hosts. *)

val paste_url_as_link :
  language:Codemirror_ml_language.Language.t ->
  state:Codemirror_ml_state.Editor_state.t ->
  Codemirror_ml_view.Clipboard.paste_payload ->
  Codemirror_ml_state.Transaction.t option
(** Return a transaction wrapping the main selection in a Markdown link when it
    contains linkable Markdown text and the plain clipboard text has a supported
    URL prefix. [None] defers to normal paste handling. *)

val extension :
  language:Codemirror_ml_language.Language.t -> Codemirror_ml_state.Extension.t
(** Make the paste policy available through the shared editor view event. *)
