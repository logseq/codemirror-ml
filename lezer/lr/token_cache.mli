(** Per-parse token and action cache. *)

type 'context t

val create :
  stream:Token.Input_stream.t ->
  tables:Tables.t ->
  tokenizers:'context Stack.t Token.t array ->
  allows:(int -> bool) ->
  specialize:
    (Token.Input_stream.t -> 'context Stack.t -> Token.Cached.t -> unit) ->
  'context t

val reset : 'context t -> unit
val main_token : 'context t -> 'context Stack.t -> Token.Cached.t
val token_start : 'context t -> default:int -> int
val fill : 'context t -> 'context Stack.t -> unit
val actions : 'context t -> int array

val length : 'context t -> int
(** The number of valid entries in [actions]. Each action is an
    [action; term; end] triple. The next fill can overwrite the array. *)
