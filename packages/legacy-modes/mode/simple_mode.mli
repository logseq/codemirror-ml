(** Ordered, regular-expression-driven stream modes. *)

type state
type pattern

val regexp : ?flags:string -> ?suffix_independent:bool -> string -> pattern
(** Upstream keeps only [i] and [u]. Context-free patterns reuse a prepared line
    with sticky matching. Set [suffix_independent] to opt in when an expression
    containing an assertion always yields the same matches and captures against
    the whole line at the current cursor. Full-Unicode patterns use exact suffix
    matching to handle cursors inside surrogate pairs. *)

type matches = {
  input : Mode.Text.t;
  captures : Mode.Text.t option array;
  groups : (Mode.Text.t * Mode.Text.t option) list option;
}
(** Capture zero is the whole match and [input] starts at the stream cursor.
    Replacing an entry in [captures] changes how a grouped token is split. *)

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

val mode_name : string Codemirror_ml_state.Typed_key.t
(** Metadata keys populated when the corresponding factory argument is provided.
*)

val merge_tokens : bool Codemirror_ml_state.Typed_key.t
val dont_indent_states : string list Codemirror_ml_state.Typed_key.t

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
