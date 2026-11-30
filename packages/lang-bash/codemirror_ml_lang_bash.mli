(** Bash syntax highlighting backed by the Fig Lezer grammar. *)

val bash_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Bash LR language, with syntax tags and line comment metadata. *)

val bash : unit -> Codemirror_ml_language.Language.Support.t
(** Install [bash_language] as the editor language. *)
