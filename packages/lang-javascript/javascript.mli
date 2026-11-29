(** Editor configuration for the Lezer JavaScript grammar. *)

open Codemirror_ml_language

type 'context languages = {
  javascript : 'context Language.Lr_language.t;
  typescript : 'context Language.Lr_language.t;
  jsx : 'context Language.Lr_language.t;
  tsx : 'context Language.Lr_language.t;
}

val define : 'context Lezer_lr.Parse.t -> 'context languages
(** Configure a JavaScript parser and the three dialects with a shared language
    facet, editor indentation, folding, and language metadata. *)

val support :
  ?jsx:bool -> ?typescript:bool -> 'context languages -> Language.Support.t
(** Install the selected language, its snippets and keywords, and local completion. *)

val close_tags :
  language:Language.t ->
  composing:bool ->
  state:Codemirror_ml_state.Editor_state.t ->
  from:int ->
  to_:int ->
  Codemirror_ml_state.Utf16.t ->
  default_insert:(unit -> Codemirror_ml_state.Transaction.t) ->
  (Codemirror_ml_state.Transaction.t * Codemirror_ml_state.Transaction.t) option
(** Compute the original insert and the following JSX close-tag transaction.
    The host supplies the composition guard and dispatches the transactions
    together. *)
