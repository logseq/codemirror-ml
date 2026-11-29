(** JavaScript, TypeScript, JSX, and TSX editor support at @codemirror/lang-javascript 6.2.5. *)

module Snippets = Snippets
module Complete = Complete
module Eslint = Eslint

open Codemirror_ml_language
open Codemirror_ml_state

val parser : Lezer_javascript.context Lezer_lr.Parse.t
(** The raw JavaScript parser, available for custom top rules and dialects. *)

val javascript_language : Lezer_javascript.context Language.Lr_language.t
val typescript_language : Lezer_javascript.context Language.Lr_language.t
val jsx_language : Lezer_javascript.context Language.Lr_language.t
val tsx_language : Lezer_javascript.context Language.Lr_language.t

val javascript : ?jsx:bool -> ?typescript:bool -> unit -> Language.Support.t
(** Select the dialect and install its snippet, keyword, and local completions. *)

val snippets : Snippets.t list
val typescript_snippets : Snippets.t list
val local_completion_source : ('view, 'node) Complete.source

val completion_path :
  (Editor_state.t, 'view) Complete.Completion.context -> Complete.path option

val auto_close_tags :
  composing:bool ->
  state:Editor_state.t ->
  from:int ->
  to_:int ->
  Utf16.t ->
  default_insert:(unit -> Transaction.t) ->
  (Transaction.t * Transaction.t) option
(** When a supported JSX input completes a tag, return the ordinary insertion
    followed by the close-tag transaction. Dispatch the two together. *)

val es_lint :
  ?config:'config ->
  'config Eslint.engine ->
  state:('view -> Editor_state.t) ->
  dispatch:('view -> Transaction.spec -> unit) ->
  'view ->
  (('view, 'node) Codemirror_ml_lint.Lint.diagnostic list, Eslint.error) result
(** Create an opt-in lint source for JavaScript-family regions. *)
