(** Indentation units, editor services, and Lezer syntax strategies. Positions
    are UTF-16 offsets. Indentation is measured in logical columns. *)

module Text = Codemirror_ml_streamparser.String_stream.Text
module Editor_state = Codemirror_ml_state.Editor_state
module Facet = Codemirror_ml_state.Facet

type indent_unit
type unit_error = Invalid_indent_unit of Text.t

val resolve_unit : Text.t list -> (indent_unit, unit_error) result
(** Use the highest-precedence value, or default to two spaces. An explicit unit
    must be nonempty homogeneous ECMAScript whitespace. *)

val get_indent_unit : tab_size:int -> indent_unit -> int
(** Return the width of the unit in columns. *)

val indent_string : tab_size:int -> indent_unit -> columns:int -> Text.t
(** Render indentation. A tab unit uses as many full-width tabs as possible,
    followed by spaces for the remaining columns. [tab_size] must be positive.
*)

val indent_unit : (Text.t, indent_unit) Facet.t
(** Read the validated, highest-precedence unit. An invalid winning value raises
    [Invalid_argument] when configuring the state. *)

val get_state_indent_unit : Editor_state.t -> int
val state_indent_string : Editor_state.t -> columns:int -> Text.t

module Indent_context : sig
  type t
  type bias = Before | After
  type line = { text : Text.t; from : int }

  val create :
    ?override_indentation:(int -> int option) ->
    ?simulate_break:int ->
    ?simulate_double_break:bool ->
    Editor_state.t ->
    t
  (** [override_indentation] is queried with the original or simulated line
      start. Return [Some columns] to override the line's indentation and [None]
      to use the document. *)

  val state : t -> Editor_state.t
  val unit : t -> int

  val indentation_override : t -> (int -> int option) option
  (** The caller's original per-line override, when configured. *)

  val line_at : ?bias:bias -> t -> int -> line
  (** Bias defaults to [After] and selects a side at the simulated break. A
      simulated double break exposes an empty line from either side. *)

  val text_after_pos : ?bias:bias -> t -> int -> Text.t
  (** Text from the position through the end of the line, up to 100 code units.
  *)

  val count_column : ?to_:int -> t -> Text.t -> int
  val column : ?bias:bias -> t -> int -> int
  val line_indent : ?bias:bias -> t -> int -> int

  val simulated_break : t -> int option
  (** As upstream, this accessor returns [None] for a configured break at
      position zero, which still participates in line simulation. *)
end

type service_result = Defer | Inherit | Columns of int
type service = Indent_context.t -> int -> service_result

val indent_service : (service, service list) Facet.t
(** Services run in facet precedence order. [Defer] tries the next service,
    [Inherit] requests the previous line's indentation, and [Columns n] chooses
    [n] directly. *)

module Tree_indent_context : sig
  type t

  val context : t -> Indent_context.t
  val pos : t -> int
  val node : t -> Lezer_common.Syntax_node.t
  val text_after : t -> Text.t
  val base_indent : t -> int

  val base_indent_for : t -> Lezer_common.Syntax_node.t -> int
  (** Reference-line indentation, skipping lines whose starts belong to
      nonancestors of the node. *)

  val continue : t -> int option
  (** Consult the rest of the syntax stack. *)
end

type strategy = Tree_indent_context.t -> int option

val indent_node_prop :
  (Lezer_common.Node_prop.type_scope, strategy) Lezer_common.Node_prop.t
(** A strategy returning [None] requests inheritance. To defer to the remaining
    syntax stack, call [Tree_indent_context.continue]. *)

val delimited_indent :
  ?align:bool -> ?units:int -> closing:Text.t -> unit -> strategy

val flat_indent : strategy

val continued_indent :
  ?except:(Text.t -> bool) -> ?units:int -> unit -> strategy
(** [except] tests the text after the position. A match uses base indentation.
*)

val get_indentation :
  ?tree:(unit -> Lezer_common.Tree.t) -> Indent_context.t -> int -> int option
(** Consult services, then the syntax tree if they all defer. The optional tree
    supplier overrides the editor's published language tree and is only called
    when needed. [None] means the indentation could not be determined. *)

val get_indentation_at :
  ?tree:(unit -> Lezer_common.Tree.t) -> Editor_state.t -> int -> int option
(** Compute indentation with default context options. *)

val indent_range :
  ?tree:(unit -> Lezer_common.Tree.t) ->
  Editor_state.t ->
  from:int ->
  to_:int ->
  Codemirror_ml_state.Change_set.t
(** Indent the lines containing [from] through [to_], inclusive. Later queries
    see newly inferred indentation on earlier changed lines. *)

val indent_on_input_rule : (Text.t -> bool) Language.Data.key
(** Add a match predicate to the language data. It receives the line prefix
    ending at the main selection head after input. For an upstream regular
    expression, supply a predicate using the configured expression and retain
    its match state across calls. *)

val indent_on_input : unit -> Codemirror_ml_state.Extension.t
(** Reindent lines with resulting selection heads after matching typed input or
    completion. The rule is read from the original main head. *)
