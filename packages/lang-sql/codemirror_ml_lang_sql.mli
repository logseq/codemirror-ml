(** Editor support for [@codemirror/lang-sql] v6.10.0. Positions, including
    completion ranges, are UTF-16 code-unit offsets. Strings provided by a
    dialect spec or namespace use UTF-8, with WTF-8 for lone surrogates. *)

type dialect_spec = {
  keywords : string option;
  builtin : string;
  types : string;
  backslash_escapes : bool;
  hash_comments : bool;
  space_after_dashes : bool;
  slash_comments : bool;
  double_quoted_strings : bool;
  double_dollar_quoted_strings : bool;
  unquoted_bit_literals : bool;
  treat_bits_as_bytes : bool;
  char_set_casts : bool;
  plsql_quoting_mechanism : bool;
  operator_chars : string;
  special_var : string;
  identifier_quotes : string;
  case_insensitive_identifiers : bool;
}
(** Use [default_spec] as the base for a custom dialect. [keywords], [types] and
    [builtin] are space-separated. Unless [keywords] is nonempty, the dialect
    uses the standard SQL words. [operator_chars] and [special_var] are sets of
    code units. An opening bracket in [identifier_quotes] uses a closing bracket
    as its terminator. *)

type dialect

val default_spec : dialect_spec
val define : dialect_spec -> dialect
val spec : dialect -> dialect_spec
val language : dialect -> unit Codemirror_ml_language.Language.Lr_language.t
val extension : dialect -> Codemirror_ml_state.Extension.t

val configure_language :
  ?name:string ->
  ?props:Lezer_common.Node_type.prop_source list ->
  ?top:string ->
  ?tokenizers:
    (unit Lezer_lr.Stack.t Lezer_lr.Token.t
    * unit Lezer_lr.Stack.t Lezer_lr.Token.t)
    list ->
  ?specializers:
    (unit Lezer_lr.Parse.specialize * unit Lezer_lr.Parse.specialize) list ->
  ?context_tracker:unit Lezer_lr.Stack.tracker ->
  ?dialect:string ->
  ?strict:bool ->
  ?wrap:Lezer_common.Parser.parse_wrapper ->
  ?buffer_length:int ->
  dialect ->
  dialect
(** Reconfigure one dialect's LR parser, retaining its language data and SQL
    spec. *)

val standard_sql : dialect
val postgresql : dialect
val mysql : dialect
val maria_sql : dialect
val mssql : dialect
val sqlite : dialect
val cassandra : dialect
val plsql : dialect

type candidate = {
  build :
    'view 'node.
    ('view, 'node) Codemirror_ml_autocomplete.Editor.host ->
    ('view, 'node) Codemirror_ml_autocomplete.Completion.t;
}
(** A completion bound to the requesting host. Its builder can supply
    backend-neutral fields and use the host for typed application behavior. *)

type column = Column of string | Option of candidate

type namespace =
  | Columns of column list
  | Namespaces of (string * namespace) list
  | Self of candidate * namespace
      (** [Columns] supplies leaf completions. [Namespaces] preserves the order
          of named properties and supports dot-separated paths with escaped
          dots. [Self] overrides the completion for a namespace's own name. *)

type keyword_kind = Keyword | Type | Variable

type config = {
  dialect : dialect;
  schema : namespace option;
  tables : candidate list;
  schemas : candidate list;
  default_table : string option;
  default_schema : string option;
  upper_case_keywords : bool;
  keyword_completion : (label:string -> kind:keyword_kind -> candidate) option;
}
(** [tables] and [schemas] retain the deprecated separate completions API. *)

val default_config : config

val keyword_completion_source :
  ?upper_case:bool ->
  ?build:(label:string -> kind:keyword_kind -> candidate) ->
  dialect ->
  Codemirror_ml_autocomplete.Editor.source

val schema_completion_source :
  config -> Codemirror_ml_autocomplete.Editor.source

val sql :
  ?dialect:dialect ->
  ?config:config ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Install the selected dialect with keyword and optional schema completion.
    [dialect] overrides the one in [config]. Both options default to standard
    SQL when omitted. *)
