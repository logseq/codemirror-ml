(** Pure query semantics from CodeMirror's search module. *)

type span = Search_text.span = { from : int; to_ : int }
type string_match = Search_cursor.string_match = { span : span; precise : bool }
type string_cursor = Search_cursor.t

val string_cursor :
  nfkd:(Search_text.t -> Search_text.t) ->
  ?normalize:(Search_text.t -> Search_text.t) ->
  ?normalize_ascii:Search_cursor.ascii_normalization ->
  ?test:(string_match -> bool) ->
  ?from:int ->
  ?to_:int ->
  query:Search_text.t ->
  Search_text.t ->
  string_cursor

val next : string_cursor -> string_match option
val next_overlapping : string_cursor -> string_match option

type capture = Search_regexp.capture = {
  text : Search_text.t;
  span : span option;
}

type regexp_match = Search_regexp.t = {
  span : span;
  matched : Search_text.t;
  captures : capture option array;
  named_captures : (Search_text.t * capture option) list;
  input : Search_text.t;
  input_offset : int;
}

type direction = Forward | Backward

type unicode = {
  nfkd : Search_text.t -> Search_text.t;
  lowercase : Search_text.t -> Search_text.t;
  cluster_break : Search_text.t -> int -> direction -> int;
}
(** For parity use JavaScript-compatible NFKD and lowercase, preserving lone
    surrogates, and CodeMirror's cluster-break semantics. At an end of the input
    the outward cluster break returns that same offset. *)

type 'context environment = {
  doc : Search_text.t;
  context : 'context;
  unicode : unicode;
  is_word : Search_text.t -> bool;
}
(** [is_word] classifies a grapheme cluster using the editor's active character
    categorizer. The empty cluster must classify as false. *)

type 'context query = private {
  search : Search_text.t;
  replace : Search_text.t;
  case_sensitive : bool;
  literal : bool;
  regexp : bool;
  whole_word : bool;
  unquoted : Search_text.t;
  test : (Search_text.t -> 'context -> span -> bool) option;
}

val query :
  ?replace:Search_text.t ->
  ?case_sensitive:bool ->
  ?literal:bool ->
  ?regexp:bool ->
  ?whole_word:bool ->
  ?test:(Search_text.t -> 'context -> span -> bool) ->
  Search_text.t ->
  'context query

val unquote : literal:bool -> Search_text.t -> Search_text.t
(** Decodes backslash-n, backslash-r, backslash-t and escaped backslashes when
    [literal] is false. *)

val valid : valid_regexp:(Search_text.t -> bool) -> 'context query -> bool

val equal : 'context query -> 'context query -> bool
(** Mirrors upstream equality, which ignores [literal] and compares predicates
    by identity. *)

val string_query_cursor :
  ?normalize_ascii:Search_cursor.ascii_normalization ->
  ?from:int ->
  ?to_:int ->
  'context environment ->
  'context query ->
  string_cursor
(** The optional bounds default to the whole document. The custom test receives
    the original matched substring after the whole-word check passes. Raises
    [Invalid_argument] for a regexp query or invalid bounds. *)

val regexp_query_cursor :
  'error Search_regexp.backend ->
  ?from:int ->
  ?to_:int ->
  'context environment ->
  'context query ->
  (Search_regexp.cursor, 'error) result
(** Uses the original pattern and an injected regexp cursor backend. Raises
    [Invalid_argument] for a string query or invalid bounds. *)

val find_string :
  ?normalize_ascii:Search_cursor.ascii_normalization ->
  'context environment ->
  'context query ->
  direction:direction ->
  selection:span ->
  string_match option
(** Navigates a string query starting from the indicated selection. Searches
    wrap at the document boundary and suppress the original selected span.
    Raises [Invalid_argument] for a regexp query or an invalid selection. *)

val find_regexp :
  'error Search_regexp.backend ->
  'context environment ->
  'context query ->
  direction:direction ->
  selection:span ->
  (regexp_match option, 'error) result
(** Navigates a regexp query with the upstream forward wrap and backward
    chunk policies. Backend compilation errors are propagated. *)
