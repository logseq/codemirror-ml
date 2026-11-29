(** Read-only packed LR tables and state queries. *)

module Word16 : sig
  type t

  val of_encoded : string -> t
  val of_array : int array -> t
  val get : t -> int -> int
  val length : t -> int
end

module Word32 : sig
  type t

  val of_encoded : string -> t
  val of_array : int array -> t
end

type t

val create :
  states:Word32.t ->
  state_data:Word16.t ->
  goto:Word16.t ->
  max_node:int ->
  min_repeat_term:int ->
  dynamic_precedences:(int * int) list ->
  t

val max_node : t -> int
val min_repeat_term : t -> int
val dynamic_precedence : t -> int -> int
val state_data : t -> Word16.t
val data_at : t -> int -> int
val state_flag : t -> int -> int -> bool
val tokenizer_mask : t -> int -> int
val default_reduce : t -> int -> int
val forced_reduce : t -> int -> int
val no_actions : t -> int -> bool
val get_goto : ?loose:bool -> t -> int -> int -> int
val has_action : t -> int -> int -> int
val all_actions : t -> int -> (int -> 'a option) -> 'a option
val valid_action : t -> int -> int -> bool
val next_states : t -> int -> (int * int) list

val add_token_actions :
  t -> int -> int -> 'a -> add:('a -> int -> bool -> unit) -> unit
(** Visit matching actions for a term in sequence order. A [true] flag
    identifies a wildcard, which applies only when no action was added. *)
