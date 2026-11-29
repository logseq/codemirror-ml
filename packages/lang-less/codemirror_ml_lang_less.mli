(** The pinned CodeMirror Less language. *)

val less_language : unit Codemirror_ml_language.Language.Lr_language.t
(** Less style sheets, with declaration indentation and block folding. *)

val less_completion_source : Codemirror_ml_autocomplete.Completion.editor_source
(** Property, variable, @-variable, and value keyword completion. *)

val less : unit -> Codemirror_ml_language.Language.Support.t
(** Less language support and its registered completion source. *)
