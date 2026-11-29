module Cached : sig
  type t = {
    mutable start : int;
    mutable value : int;
    mutable end_ : int;
    mutable extended : int;
    mutable look_ahead : int;
    mutable mask : int;
    mutable context : int;
  }

  val create : unit -> t
end

module Input_stream : sig
  type t
  (** A tokenization cursor over a set of UTF-16 input ranges. *)

  val create : Lezer_common.Input.t -> Lezer_common.Range.t array -> t
  (** Ranges must be nonempty as an array, sorted, and non-overlapping. *)

  val end_ : t -> int
  val pos : t -> int

  val next : t -> int
  (** The code unit at the cursor, or [-1] at the end of the stream. *)

  val clip_pos : t -> int -> int
  (** Move a position in a gap to the next included position or stream end. *)

  val peek : t -> int -> int
  (** Read at an offset from the cursor, counting only included code units.
      Returns [-1] outside the stream. Lookahead is recorded automatically. *)

  val advance : ?count:int -> t -> int
  (** Consume [count] code units (default [1]), skipping gaps, and return the
      new [next]. *)

  val reset : ?token:Cached.t -> t -> int -> unit
  (** Set the cursor to an included absolute position or the stream end. When
      given a cached token, begin a new tokenization attempt in it. *)

  val read : t -> from:int -> to_:int -> Lezer_common.Input.Text.t
  (** Read text between two absolute positions. *)

  val accept_token : ?end_offset:int -> t -> int -> unit
  (** Accept the given term at the cursor or the given relative offset. Raises
      [Invalid_argument] if the endpoint is outside the stream or precedes the
      token's start. *)

  val accept_token_to : t -> int -> int -> unit
  (** Accept the given term at an absolute endpoint. *)
end

type 'stack t

val external_ :
  ?contextual:bool ->
  ?fallback:bool ->
  ?extend:bool ->
  (Input_stream.t -> 'stack -> unit) ->
  'stack t

val local_group : ?else_token:int -> precedence:int -> string -> 'stack t
(** Decode a local tokenizer's DFA and its precedence table. *)

val local_group_values :
  ?else_token:int -> precedence:int -> int array -> 'stack t
(** Make a local tokenizer from decoded data. The tokenizer copies the table. *)

val group :
  data:Tables.Word16.t ->
  id:int ->
  precedence_data:Tables.Word16.t ->
  precedence:int ->
  'stack t
(** Build a tokenizer from the given group of a generated DFA. The tokenizer
    shares both tables with the parser. *)

val run : 'stack t -> allows:(int -> bool) -> Input_stream.t -> 'stack -> unit
val contextual : 'stack t -> bool
val fallback : 'stack t -> bool
val extend : 'stack t -> bool
