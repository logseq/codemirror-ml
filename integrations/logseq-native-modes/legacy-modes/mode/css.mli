(** CodeMirror Legacy Modes 6.5.5 CSS tokenizer and dialect factory. *)

type state

type token_type =
  | Unknown
  | At_rule of Mode.Text.t
  | Punctuation of char
  | Compare
  | String
  | Hash
  | Important
  | Unit
  | Variable_definition
  | Variable
  | Meta
  | Select_operator
  | Qualifier
  | Word
  | Comment
  | Operator
  | Interpolation
  | Atom

type hook_result =
  | Fallback
  | Token of string option * token_type
  | Style of string option

type tokenizer = Mode.Stream.t -> state -> hook_result

val set_tokenizer : state -> tokenizer option -> unit
(** Set a continuation for subsequent tokens. [None] resumes the base tokenizer.
    Return [Fallback] from a character hook to run the base rule for that
    character. [Style] keeps the last token type in this mode instance. *)

type config = {
  name : string;
  inline : bool;
  token_hooks : (int * tokenizer) list;
      (** The initial UTF-16 code unit has already been consumed by the time the
          hook runs. The first hook for each code unit wins. *)
  document_types : string list;
      (** Keys used verbatim. The lexer lowercases tokens for the other keyword
          tables before lookup. *)
  media_types : string list;
  media_features : string list;
  media_value_keywords : string list;
  property_keywords : string list;
  non_standard_property_keywords : string list;
  font_properties : string list;
  counter_descriptors : string list;
  color_keywords : string list;
  value_keywords : string list;
  allow_nested : bool;
  line_comment : string option;
  supports_at_component : bool;
  highlight_non_standard_property_keywords : bool;
}

type keywords = {
  properties : string list;
  colors : string list;
  fonts : string list;
  values : string list;
  all : string list;
}

val keywords : keywords

val default_config : config
(** Upstream factory defaults, with an empty name for an unnamed mode. *)

val mk_css : config -> state Mode.t
val css : state Mode.t
val s_css : state Mode.t
val less : state Mode.t
val gss : state Mode.t
