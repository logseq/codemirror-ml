(** Completion sources from the pinned Python language package. *)

val local_completion_source : Codemirror_ml_autocomplete.Editor.source
(** Locally defined names in the syntax scopes enclosing the query position. *)

val global_completion : Codemirror_ml_autocomplete.Editor.source
(** Built-in Python globals and keyword snippets. *)
