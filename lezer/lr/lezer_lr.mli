(** Shared native and Melange runtime for generated Lezer LR grammars. *)

module Token : sig
  module Input_stream : sig
    type t = Token.Input_stream.t
    (** A UTF-16 tokenization cursor that skips gaps between parse ranges. *)

    val pos : t -> int

    val next : t -> int
    (** The next code unit, or [-1] at end of input. *)

    val peek : t -> int -> int
    (** Read at a relative offset without advancing. Returns [-1] outside the
        stream and records forward lookahead. *)

    val advance : ?count:int -> t -> int
    (** Consume code units (default one) and return the new [next]. *)

    val read : t -> from:int -> to_:int -> Lezer_common.Input.Text.t
    (** Read the included code units between two absolute positions without
        moving the cursor. *)

    val accept_token : ?end_offset:int -> t -> int -> unit
    (** Accept a term at the cursor or at the given relative offset. *)

    val accept_token_to : t -> int -> int -> unit
    (** Accept a term at the given absolute input position. *)
  end

  type 'stack t = 'stack Token.t

  val external_ :
    ?contextual:bool ->
    ?fallback:bool ->
    ?extend:bool ->
    (Input_stream.t -> 'stack -> unit) ->
    'stack t
  (** Create a tokenizer that scans input and accepts a term. Contextual results
      are recomputed for each parser action. A fallback runs after an earlier
      tokenizer accepts a term with no applicable action. An extending tokenizer
      adds actions without ending tokenization. *)

  val local_group : ?else_token:int -> precedence:int -> string -> 'stack t

  val local_group_values :
    ?else_token:int -> precedence:int -> int array -> 'stack t
  (** Build a tokenizer with a local DFA and an optional fallback term. *)
end

module Stack : sig
  type 'context t = 'context Stack.t
  type 'context tracker = 'context Stack.tracker

  val tracker :
    ?shift:('context -> int -> 'context t -> Token.Input_stream.t -> 'context) ->
    ?reduce:('context -> int -> 'context t -> Token.Input_stream.t -> 'context) ->
    ?reuse:
      ('context ->
      Lezer_common.Tree.t ->
      'context t ->
      Token.Input_stream.t ->
      'context) ->
    ?hash:('context -> int) ->
    ?strict:bool ->
    start:'context ->
    unit ->
    'context tracker
  (** Track immutable context on a stack branch. Strict trackers, the default,
      record context hashes and require a matching hash when reusing a node. *)

  val pos : 'context t -> int
  val context : 'context t -> 'context option
  val can_shift : 'context t -> int -> bool
  val dialect_enabled : 'context t -> int -> bool
  val parser : 'context t -> Lezer_common.Parser.t
  val get_name : 'context t -> int -> string option
end

module Parse : module type of Parse
