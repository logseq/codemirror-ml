(** C++ language support, based on [@codemirror/lang-cpp] 6.0.3. *)

val cpp_language : unit Codemirror_ml_language.Language.Lr_language.t
(** C++ parsing, highlighting, language metadata, indentation, and folding. *)

val cpp : unit -> Codemirror_ml_language.Language.Support.t
(** Install the C++ language in an editor state. *)
