(** Python editor language support and completion. *)

val python_language : Lezer_python.context Codemirror_ml_language.Language.Lr_language.t
(** The pinned Lezer Python parser with editor indentation, folding and language data. *)

val python : unit -> Codemirror_ml_language.Language.Support.t
(** Install the Python language and its local and global completion sources. *)

val local_completion_source : Codemirror_ml_autocomplete.Editor.source
(** Locally defined names in the syntax scopes enclosing the query position. *)

val global_completion : Codemirror_ml_autocomplete.Editor.source
(** Built-in Python globals and keyword snippets. *)
