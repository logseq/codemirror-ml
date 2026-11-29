(** Typed host adapter for the pinned JavaScript package's optional ESLint source. *)

open Codemirror_ml_state

type severity = Warning | Error

type position = { line : int; column : int }
(** ESLint's one-based UTF-16 line and column. *)

type fix = { from : int; to_ : int; text : Utf16.t }
(** Zero-based UTF-16 offsets relative to the linted JavaScript region. *)

type message = {
  position : position;
  end_position : position option;
  message : string;
  rule_id : string option;
  severity : severity;
  fix : fix option;
}

type source_type = Module

type default_config = {
  ecma_version : int;
  source_type : source_type;
  environments : string list;
  rules : (string * severity) list;
}

type 'config engine = {
  recommended_rules : unit -> string list;
  make_default_config : default_config -> 'config;
  verify : Utf16.t -> 'config -> message list;
}
(** The host supplies an ESLint implementation and translates its configuration
    and results at the backend boundary. *)

type error =
  | Invalid_position of position
  | Invalid_range of Codemirror_ml_lint.Lint.range

val source :
  language:Codemirror_ml_language.Language.t ->
  ?config:'config ->
  'config engine ->
  state:('view -> Editor_state.t) ->
  dispatch:('view -> Transaction.spec -> unit) ->
  'view ->
  (('view, 'node) Codemirror_ml_lint.Lint.diagnostic list, error) result
(** Lint regions of the configured language and offer ESLint's fixes as
    diagnostic actions. When omitted, the configuration enables the pinned
    environments and recommended rules. *)
