(** LR parse stacks and immutable context trackers. *)

type 'ctx t
type 'ctx tracker

val tracker :
  ?shift:('ctx -> int -> 'ctx t -> Token.Input_stream.t -> 'ctx) ->
  ?reduce:('ctx -> int -> 'ctx t -> Token.Input_stream.t -> 'ctx) ->
  ?reuse:('ctx -> Lezer_common.Tree.t -> 'ctx t -> Token.Input_stream.t -> 'ctx) ->
  ?hash:('ctx -> int) ->
  ?strict:bool ->
  start:'ctx ->
  unit ->
  'ctx tracker
(** Supplied callbacks receive the stream at the start of the shifted, reduced,
    or reused input. Return the original context value when it has not changed.
    Strict trackers, enabled by default, check the context hash before an
    incremental parse can reuse a node. *)

val pos : 'ctx t -> int
val context : 'ctx t -> 'ctx option
val dialect_enabled : 'ctx t -> int -> bool

val can_shift : 'ctx t -> int -> bool
(** Whether a term can be shifted, possibly after reductions. The stack and its
    context are left untouched. *)

val get_name : 'ctx t -> int -> string option
val parser : 'ctx t -> Lezer_common.Parser.t

module Internal : sig
  val start :
    tables:Tables.t ->
    node_set:Lezer_common.Node_set.t ->
    parser:Lezer_common.Parser.t ->
    stream:Token.Input_stream.t ->
    tracker:'ctx tracker option ->
    store_reused:(Lezer_common.Tree.t -> int) ->
    big_reduction:(int -> int -> unit) ->
    dialect_enabled:(int -> bool) ->
    get_name:(int -> string option) ->
    state:int ->
    pos:int ->
    'ctx t

  val state : 'ctx t -> int
  val reduce_pos : 'ctx t -> int
  val pos : 'ctx t -> int
  val score : 'ctx t -> int

  val depth : 'ctx t -> int
  (** Number of scalar slots used by the state triplets. *)

  val buffer_length : 'ctx t -> int
  (** Number of scalar slots used by the local output records. *)

  val last_frame_start : 'ctx t -> int option
  val buffer_last_end : 'ctx t -> int option
  val context_hash : 'ctx t -> int
  val strict_context : 'ctx t -> bool
  val set_look_ahead : 'ctx t -> int -> bool
  val reduce : 'ctx t -> int -> unit

  val apply : 'ctx t -> int -> int -> int -> int -> unit
  (** [apply stack action term start end_] changes the stack and its output. *)

  val use_node : 'ctx t -> Lezer_common.Tree.t -> int -> int -> unit
  (** [use_node stack tree state start] adds already parsed output. *)

  val split : 'ctx t -> 'ctx t
  val force_reduce : 'ctx t -> bool
  val force_all : 'ctx t -> 'ctx t
  val close : 'ctx t -> unit
  val dead_end : 'ctx t -> bool

  val restart : 'ctx t -> unit
  (** Restart a stack with exactly one state below its current state. *)

  val same_state : 'ctx t -> 'ctx t -> bool
  val recover_by_delete : 'ctx t -> int -> int -> unit
  val recover_by_insert : 'ctx t -> int -> 'ctx t list

  val buffer_cursor : 'ctx t -> Lezer_common.Tree_build.Buffer_cursor.t
  (** Read output from the end. Leave the stack unchanged while reading. *)
end
