type spec = {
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

type dialect

val default_spec : spec
val dialect : spec -> dialect
val words : dialect -> (string * int) list
val sql_types : string
val sql_keywords : string
val tokens_for : dialect -> unit Lezer_lr.Stack.t Lezer_lr.Token.t
val tokens : unit Lezer_lr.Stack.t Lezer_lr.Token.t
