(** SQL and its bundled dialects in [@codemirror/legacy-modes] 6.5.5. *)

type state

type support =
  | Odbc_dot_table
  | Decimalless_float
  | Zeroless_float
  | Binary_number
  | Hex_number
  | Double_quote
  | N_char_cast
  | Charset_cast
  | Escape_constant
  | Comment_slash_slash
  | Comment_hash
  | Comment_space_required

type hook_result =
  | Decline
  | Style of string option
      (** [Decline] resumes ordinary classification at the hook's resulting
          cursor. *)

val sql :
  ?client:string list ->
  ?atoms:string list ->
  ?builtin:string list ->
  ?keywords:string list ->
  ?operator_chars:(int -> bool) ->
  ?support:support list ->
  ?hooks:(int * (Mode.Stream.t -> state -> hook_result)) list ->
  ?date_sql:string list ->
  ?backslash_string_escapes:bool ->
  ?brackets:(int -> bool) ->
  ?punctuation:(int -> bool) ->
  unit ->
  state Mode.t
(** The configuration's character predicates and hook keys use UTF-16 code
    units. Vocabulary keys are matched against the lowercased input. *)

val standard_sql : state Mode.t
val ms_sql : state Mode.t
val my_sql : state Mode.t
val maria_db : state Mode.t
val sqlite : state Mode.t
val cassandra : state Mode.t
val pl_sql : state Mode.t
val hive : state Mode.t
val pg_sql : state Mode.t
val gql : state Mode.t
val gp_sql : state Mode.t
val spark_sql : state Mode.t
val esper : state Mode.t
