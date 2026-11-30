(** Native highlighting for Django templates and Tornado templates. *)

val django_language : unit Codemirror_ml_language.Language.Lr_language.t
(** Django template syntax without a base language. *)

val tornado_language : unit Codemirror_ml_language.Language.Lr_language.t
(** Tornado template syntax without a base language. *)

val django :
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Highlight Django syntax and overlay the base (HTML by default) on text. *)

val tornado :
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Highlight Tornado syntax and overlay the base (HTML by default) on text. *)
