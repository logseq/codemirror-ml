(* Port of @codemirror/lang-sql src/sql.ts at 62abf00f18da6146b8de63f654a48b0faabd9f7a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Editor = Codemirror_ml_autocomplete.Editor
module Completion = Codemirror_ml_autocomplete.Completion

type dialect_spec = Tokens.spec = {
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

type dialect = {
  tokens : Tokens.dialect;
  language : unit Language.Lr_language.t;
  spec : dialect_spec;
}

let default_spec = Tokens.default_spec
let spec dialect = dialect.spec
let language dialect = dialect.language
let editor_language dialect = Language.Lr_language.language (language dialect)
let extension dialect = Language.extension (editor_language dialect)

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_ [ ("Statement", Indent.continued_indent ()) ])

let folding =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "Statement",
           fun node state ->
             let from = Syntax_node.from node in
             let line = Text.line_bounds_at (Editor_state.doc state) from in
             Some
               {
                 Range.from = min (from + 100) line.to_;
                 to_ = Syntax_node.to_ node;
               } );
         ( "BlockComment",
           fun node _ ->
             Some
               {
                 Range.from = Syntax_node.from node + 2;
                 to_ = Syntax_node.to_ node - 2;
               } );
       ])

let highlighting =
  let open Highlight in
  match
    style_tags
      [
        ("Keyword", [ Tags.keyword ]);
        ("Type", [ Tags.type_name ]);
        ("Builtin", [ Tags.standard Tags.name ]);
        ("Bits", [ Tags.number ]);
        ("Bytes", [ Tags.string ]);
        ("Bool", [ Tags.bool ]);
        ("Null", [ Tags.null ]);
        ("Number", [ Tags.number ]);
        ("String", [ Tags.string ]);
        ("Identifier", [ Tags.name ]);
        ("QuotedIdentifier", [ Tags.special Tags.string ]);
        ("SpecialVar", [ Tags.special Tags.name ]);
        ("LineComment", [ Tags.line_comment ]);
        ("BlockComment", [ Tags.block_comment ]);
        ("Operator", [ Tags.operator ]);
        ("Semi Punctuation", [ Tags.punctuation ]);
        ("( )", [ Tags.paren ]);
        ("{ }", [ Tags.brace ]);
        ("[ ]", [ Tags.square_bracket ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid SQL highlight selector"

let base_parser =
  match
    Lezer_lr.Parse.deserialize (Parser_data.spec ~tokens:Tokens.tokens ())
  with
  | Error message -> failwith ("Invalid SQL parser tables: " ^ message)
  | Ok parser ->
      Lezer_lr.Parse.configure
        ~props:[ indentation; folding; highlighting ]
        parser

let language_data =
  let open Language.Data in
  let utf16 = Utf16.of_utf8 in
  empty
  |> set comment_tokens
       {
         line = Some (utf16 "--");
         block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
       }
  |> set close_brackets
       {
         brackets = Some (List.map utf16 [ "("; "["; "{"; "'"; "\""; "`" ]);
         before = None;
         string_prefixes = None;
       }

let define spec =
  let tokens = Tokens.dialect spec in
  let parser =
    Lezer_lr.Parse.configure
      ~tokenizers:[ (Tokens.tokens, Tokens.tokens_for tokens) ]
      base_parser
  in
  let language =
    Language.Lr_language.define ~name:"sql" ~language_data parser
  in
  { tokens; language; spec }

let configure_language ?name ?props ?top ?tokenizers ?specializers
    ?context_tracker ?dialect ?strict ?wrap ?buffer_length sql_dialect =
  let language =
    Language.Lr_language.configure ?name ?props ?top ?tokenizers ?specializers
      ?context_tracker ?dialect ?strict ?wrap ?buffer_length
      sql_dialect.language
  in
  { sql_dialect with language }

let standard_sql = define Dialect_specs.standard_sql
let postgresql = define Dialect_specs.postgresql
let mysql = define Dialect_specs.mysql
let maria_sql = define Dialect_specs.maria_sql
let mssql = define Dialect_specs.mssql
let sqlite = define Dialect_specs.sqlite
let cassandra = define Dialect_specs.cassandra
let plsql = define Dialect_specs.plsql

type candidate = Complete.candidate = {
  build :
    'view 'node.
    ('view, 'node) Codemirror_ml_autocomplete.Editor.host ->
    ('view, 'node) Codemirror_ml_autocomplete.Completion.t;
}

type column = Complete.column = Column of string | Option of candidate

type namespace = Complete.namespace =
  | Columns of column list
  | Namespaces of (string * namespace) list
  | Self of candidate * namespace

type keyword_kind = Complete.keyword_kind = Keyword | Type | Variable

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

let default_config =
  {
    dialect = standard_sql;
    schema = None;
    tables = [];
    schemas = [];
    default_table = None;
    default_schema = None;
    upper_case_keywords = false;
    keyword_completion = None;
  }

let default_keyword ~label ~kind =
  let utf16 text =
    Lezer_common.Input.Text.of_wtf8 text |> Utf16.to_code_units
  in
  let label = utf16 label in
  let kind =
    utf16
      (match kind with
      | Keyword -> "keyword"
      | Type -> "type"
      | Variable -> "variable")
  in
  { build = (fun _ -> Completion.make ~kind ~boost:(-1.) label) }

let keyword_completion_source ?(upper_case = false) ?(build = default_keyword)
    dialect =
  Complete.complete_keywords dialect.tokens ~upper_case build

let schema_completion_source config =
  match config.schema with
  | None -> { Editor.run = (fun _ _ -> Completion.Immediate None) }
  | Some schema ->
      Complete.complete_from_schema schema ~tables:config.tables
        ~schemas:config.schemas ~default_table:config.default_table
        ~default_schema:config.default_schema config.dialect.spec

let sql ?dialect ?(config = default_config) () =
  let dialect = Option.value dialect ~default:config.dialect in
  let config = { config with dialect } in
  let language = editor_language dialect in
  let source extension =
    Facet.of_ (Language.data language)
      (Language.Data.set Codemirror_ml_autocomplete.Completion.language_data (Editor.bind extension) Language.Data.empty)
  in
  let keywords =
    keyword_completion_source dialect ~upper_case:config.upper_case_keywords
      ?build:config.keyword_completion
  in
  let support =
    match config.schema with
    | None -> source keywords
    | Some _ ->
        Extension.group
          [ source (schema_completion_source config); source keywords ]
  in
  Language.Support.create ~support language
