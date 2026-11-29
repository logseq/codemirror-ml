(** Language support for Lezer grammar files. *)

val lezer_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Lezer grammar language with syntax highlighting and folding. *)

val lezer : unit -> Codemirror_ml_language.Language.Support.t
(** Create the language support extension for a Lezer grammar editor. *)
