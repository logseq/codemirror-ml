(** Liquid template parsing and editor language support. *)

module Complete : module type of Complete

val tag_language : unit Codemirror_ml_language.Language.Lr_language.t
(** Liquid directives, interpolations, and text regions, with editor properties
    and language data. *)

val with_base :
  Codemirror_ml_language.Language.t ->
  unit Codemirror_ml_language.Language.Lr_language.t
(** Overlay the base parser on Liquid text and raw text. *)

val liquid_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Liquid language with the default HTML overlay. *)

type completion_options = {
  for_host :
    'view 'node.
    ('view, 'node) Codemirror_ml_autocomplete.Editor.host ->
    ('view, 'node) Complete.config;
}
(** Configuration can construct typed completion options for each backend. *)

val liquid_completion_source :
  ?config:('view, 'node) Complete.config -> unit -> ('view, 'node) Complete.source

val close_percent_brace : Codemirror_ml_state.Extension.t
(** Input extension for pairing a typed percent next to an existing brace. *)

val liquid :
  ?completion:completion_options ->
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install Liquid over HTML or a caller-supplied base. Includes the base's
    support, Liquid completions, the percent input handler, and brace pairing
    in the base regions. *)
