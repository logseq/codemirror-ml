(** Configuration for a line-oriented tokenizer with typed state and metadata. *)

type ('state, 'language_data) t = {
  name : string;
  start_state : int -> 'state;
  token : String_stream.t -> 'state -> string option;
  blank_line : 'state -> int -> unit;
  copy_state : 'state -> 'state;
  indent : 'state -> String_stream.Text.t -> unit_width:int -> int option;
  indent_number : 'state -> String_stream.Text.t -> unit_width:int -> float option;
  language_data : 'language_data option;
  merge_tokens : bool;
  token_ends_in_bracket : ('state -> bool) option;
}

val create :
  ?name:string ->
  ?blank_line:('state -> int -> unit) ->
  ?indent:('state -> String_stream.Text.t -> unit_width:int -> int option) ->
  ?indent_number:('state -> String_stream.Text.t -> unit_width:int -> float option) ->
  ?language_data:'language_data ->
  ?merge_tokens:bool ->
  ?token_ends_in_bracket:('state -> bool) ->
  start_state:(int -> 'state) ->
  copy_state:('state -> 'state) ->
  (String_stream.t -> 'state -> string option) ->
  ('state, 'language_data) t
(** Stateful tokenizers supply a copy operation for their OCaml state.
    Immutable states can use [Fun.id], and stateless tokenizers can use [unit].
    [indent_number] preserves the upstream numeric result, including fractional
    columns and NaN. It defaults to converting [indent] to floats.
    [token_ends_in_bracket] describes the last successful token. It is true
    when the last UTF-16 code unit is one of the structural delimiters
    [()], [[]] or [{}]. Supplying this callback enables structural-only
    matching for the language. *)
