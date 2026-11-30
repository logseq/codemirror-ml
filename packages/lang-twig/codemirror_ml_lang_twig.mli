(** Twig syntax highlighting based on [@ssddanbrown/codemirror-lang-twig] 1.1.1. *)

val twig_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Twig template parser with highlighting and block comment metadata.
    Text outside Twig constructs is plain text. *)

val twig :
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install Twig support. With [base], parse the text outside Twig constructs
    using that language and include its support extensions. *)
