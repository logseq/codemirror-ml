(** Ordered, regular-expression-driven stream modes. *)

type state
type pattern

val regexp : ?flags:string -> ?suffix_independent:bool -> string -> pattern
(** Upstream keeps only [i] and [u]. A suffix-independent expression must yield
    identical matches and captures when run at the cursor with sticky matching.
    This excludes expressions that can inspect text before the cursor.
    Full-Unicode patterns always use exact suffix matching. *)

type matches = {
  input : Mode.Text.t;
  captures : Mode.Text.t option array;
  groups : (Mode.Text.t * Mode.Text.t option) list option;
}
(** Capture zero is the whole match and [input] starts at the stream cursor. *)

type computed = No_style | Name of string | Names of string option list

type token =
  | Unstyled
  | Style of string
  | Captures of string option list
  | Compute of (matches -> computed)

type transition = Stay | Next of string | Push of string | Pop
type rule

val rule :
  ?regexp:pattern ->
  ?token:token ->
  ?sol:bool ->
  ?transition:transition ->
  ?indent:bool ->
  ?dedent:bool ->
  ?dedent_if_line_start:bool ->
  unit ->
  rule

type error =
  | Duplicate_state of string
  | Undefined_state of string
  | Invalid_regexp of string * Codemirror_regexp.compile_error

val simple_mode :
  ?name:string ->
  ?language_data:Mode.metadata ->
  ?merge_tokens:bool ->
  ?dont_indent_states:string list ->
  start:rule list ->
  (string * rule list) list ->
  (state Mode.t, error) result

val simple_mode_exn :
  ?name:string ->
  ?language_data:Mode.metadata ->
  ?merge_tokens:bool ->
  ?dont_indent_states:string list ->
  start:rule list ->
  (string * rule list) list ->
  state Mode.t
(** Use for statically defined modes. Raises [Invalid_argument] for an invalid
    state reference or expression. *)
