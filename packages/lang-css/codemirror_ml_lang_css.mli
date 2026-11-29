(** CSS language and parser-aware completions. *)

val css_language : unit Codemirror_ml_language.Language.Lr_language.t
val css : unit -> Codemirror_ml_language.Language.Support.t
val css_completion_source : Codemirror_ml_autocomplete.Editor.source

val define_css_completion_source :
  (Lezer_common.Tree.Syntax_node.t -> bool) ->
  Codemirror_ml_autocomplete.Editor.source
(** Create a completion source for a CSS dialect. The predicate identifies
    syntax nodes that can act as completable variables, both in declarations and
    at the query position. *)

val property_names :
  (unit -> string list option) -> Codemirror_ml_state.Extension.t
(** Supply enumerable string-valued names from the host CSS style object. [None]
    represents an unavailable CSSOM and is retried on the next property query.
    The first available result is normalized, sorted, and cached for this
    extension. Without a provider the property list is empty, as in upstream
    runtimes without a DOM. *)
