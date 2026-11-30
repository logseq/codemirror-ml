(** CodeMirror Legacy Modes 6.5.5 C-like mode and built-in dialects. *)

type state
type context
type context_kind = Top | Statement | Delimiter of int
type previous_token = Style of string | Punctuation of int | New_statement

val context_kind : context -> context_kind
val context_indentation : context -> int
val context_column : context -> int
val context_alignment : context -> bool option
val context_token : context -> Mode.Text.t option
val parent_context : context -> context option
val state_context : state -> context
val state_indentation : state -> int
val at_start_of_line : state -> bool
val previous_token : state -> previous_token option

type tokenizer = Mode.Stream.t -> state -> string option
type hook_result = Continue | Token of string option

val set_tokenizer : state -> tokenizer option -> unit
(** Install an immutable continuation, cleared by [None]. *)

type vocabulary

val words : string list -> vocabulary

val recognize : (Mode.Text.t -> bool) -> vocabulary
(** Predicate vocabularies contribute no completion entries. *)

type config

val config :
  name:string ->
  ?statement_indent_unit:int ->
  ?dont_align_calls:bool ->
  ?keywords:vocabulary ->
  ?types:vocabulary ->
  ?builtin:vocabulary ->
  ?block_keywords:vocabulary ->
  ?def_keywords:vocabulary ->
  ?atoms:vocabulary ->
  ?hooks:(int * (Mode.Stream.t -> state -> hook_result)) list ->
  ?token_hook:(Mode.Stream.t -> state -> string option -> hook_result) ->
  ?indent_hook:(state -> context -> Mode.Text.t -> int -> int option) ->
  ?multi_line_strings:bool ->
  ?indent_statements:bool ->
  ?indent_switch:bool ->
  ?namespace_separator:Mode.Text.t ->
  ?is_punctuation_char:(int -> bool) ->
  ?number_start:(int -> bool) ->
  ?number:Codemirror_regexp.t ->
  ?is_operator_char:(int -> bool) ->
  ?is_identifier_char:(int -> bool) ->
  ?is_reserved_identifier:(Mode.Text.t -> bool) ->
  ?type_first_definitions:bool ->
  ?dont_indent_statements:(Mode.Text.t -> bool) ->
  ?allman_indentation:bool ->
  ?style_defs:bool ->
  ?language_data:Mode.metadata ->
  unit ->
  config
(** Hook dispatch uses UTF-16 code units. A custom number expression matches at
    the current stream offset. [language_data] overrides matching default keys.
    [namespace_separator], if supplied, must be nonempty. *)

val clike : config -> state Mode.t
val c : state Mode.t
val cpp : state Mode.t
val java : state Mode.t
val csharp : state Mode.t
val scala : state Mode.t
val kotlin : state Mode.t
val shader : state Mode.t
val nes_c : state Mode.t
val objective_c : state Mode.t
val objective_cpp : state Mode.t
val squirrel : state Mode.t
val ceylon : state Mode.t
val dart : state Mode.t
