module Editor = Codemirror_ml_autocomplete.Editor

type candidate = {
  build :
    'view 'node.
    ('view, 'node) Editor.host ->
    ('view, 'node) Codemirror_ml_autocomplete.Completion.t;
}

type column = Column of string | Option of candidate

type namespace =
  | Columns of column list
  | Namespaces of (string * namespace) list
  | Self of candidate * namespace

type keyword_kind = Keyword | Type | Variable

val complete_keywords :
  Tokens.dialect ->
  upper_case:bool ->
  (label:string -> kind:keyword_kind -> candidate) ->
  Editor.source

val complete_from_schema :
  namespace ->
  tables:candidate list ->
  schemas:candidate list ->
  default_table:string option ->
  default_schema:string option ->
  Tokens.spec ->
  Editor.source
