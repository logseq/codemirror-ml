(** Liquid template parsing and editor language support. *)

module Complete : module type of Complete

val tag_language : unit Codemirror_ml_language.Language.Lr_language.t
(** Liquid directives, interpolations, and text regions, with editor properties
    and language data. *)

val with_base :
  Codemirror_ml_language.Language.t ->
  unit Codemirror_ml_language.Language.Lr_language.t
(** Overlay the base parser on Liquid text and raw text. *)

val liquid_with_base :
  ?completion:(
    ('view, 'node) Complete.source Codemirror_ml_language.Language.Data.key
    * ('view, 'node) Complete.config) ->
  base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install Liquid over a caller-supplied base. Retains its support extensions
    and sets the base region's closing bracket list to ["{"]. Supply the host's
    completion-source key to install Liquid completion language data. *)
