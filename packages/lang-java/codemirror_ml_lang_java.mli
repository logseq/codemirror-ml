(** Java language support, based on [@codemirror/lang-java] 6.0.2. *)

val java_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Java grammar with editor language data, indentation, and folding. *)

val java : unit -> Codemirror_ml_language.Language.Support.t
(** Install Java language support in an editor state. *)
