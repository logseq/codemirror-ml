(** Backend-neutral highlight styles and registration selection from
    [@codemirror/language]. *)

module Highlight_style : sig
  type presentation = Class of string | Declarations of Style_mod.Style_spec.t

  type tag_style = {
    tags : Codemirror_ml_lezer_highlight.Highlight.Tag.t list;
    presentation : presentation;
  }

  type rule = private { index : int; presentation : presentation }
  type t

  val define :
    ?all:presentation ->
    ?theme_type:Codemirror_ml_view.Theme.kind ->
    tag_style list ->
    t

  val specs : t -> tag_style list
  (** Original tag associations and presentation, in definition order. *)

  val rules : t -> rule list
  (** Every rule in definition order, with [all] first if present. Later
      generated rules take precedence when declarations conflict. Indices are
      local to this style and identify rules even if their declarations are the
      same. *)

  val style :
    t -> Codemirror_ml_lezer_highlight.Highlight.Tag.t list -> rule list
  (** Matching rules in input tag order, retaining duplicates, with [all] first
      if present. Use [rules] when realizing declaration precedence. *)

  val theme_type : t -> Codemirror_ml_view.Theme.kind option

  val style_module : t -> Style_mod.t option
  (** The CSS rules for generated classes, in declaration precedence order. *)

  val to_highlighter :
    ?scope:(Lezer_common.Node_type.t -> bool) ->
    t ->
    Codemirror_ml_lezer_highlight.Highlight.Highlighter.t
  (** Resolve matching rules to generated or external class names. *)
end

type 'scope registration

val syntax_highlighting :
  ?fallback:bool ->
  ?scope:('scope -> bool) ->
  Highlight_style.t ->
  'scope registration
(** Scopes are predicates over the caller's top-node type. Integration can use a
    node identity predicate or a language-data property match. *)

type match_ = { style : Highlight_style.t; rules : Highlight_style.rule list }
type 'scope active

val active_highlighters :
  theme:Codemirror_ml_view.Theme.kind ->
  'scope registration list ->
  'scope active
(** Select active registrations once per editor configuration and effective
    theme. This selection can be reused across syntax tokens. *)

val highlighting_for_active :
  ?scope:'scope ->
  'scope active ->
  Codemirror_ml_lezer_highlight.Highlight.Tag.t list ->
  match_ list
(** Match a previously selected list of active registrations. *)

val highlighting_for :
  theme:Codemirror_ml_view.Theme.kind ->
  ?scope:'scope ->
  'scope registration list ->
  Codemirror_ml_lezer_highlight.Highlight.Tag.t list ->
  match_ list
(** Select non-fallback registrations matching [theme] first. If there are none,
    use only the first fallback, regardless of that fallback's theme type. Scope
    and tag matching happen after that selection. A scoped registration requires
    a supplied scope. Results preserve registration order and identify the style
    that owns each set of matching rules. *)

val default_highlight_style : Highlight_style.t
