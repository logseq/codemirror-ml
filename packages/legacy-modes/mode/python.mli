(** Legacy Python and Cython stream tokenizers. *)

type state
type pattern

val pattern : ?flags:string -> string -> pattern
(** Compile an ECMAScript pattern for a custom tokenizer rule. *)

val mk_python :
  ?version:float ->
  ?hanging_indent:int ->
  ?single_line_string_errors:bool ->
  ?delimiters:pattern ->
  ?single_delimiters:pattern ->
  ?single_operators:pattern ->
  ?double_operators:pattern ->
  ?double_delimiters:pattern ->
  ?triple_delimiters:pattern ->
  ?operators:pattern ->
  ?identifiers:pattern ->
  ?extra_keywords:string list ->
  ?extra_builtins:string list ->
  unit ->
  state Mode.t
(** Matches upstream [mkPython]. Versions below 3 select Python 2 rules, except
    zero, which selects the default dialect. Additional keyword and builtin
    entries are ECMAScript regular expression fragments. *)

val python : state Mode.t
val cython : state Mode.t
