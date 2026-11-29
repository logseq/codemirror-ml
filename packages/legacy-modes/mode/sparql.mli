(** SPARQL mode in [@codemirror/legacy-modes] 6.5.5. *)

type state

val sparql : state Mode.t

module Internal : sig
  val create :
    name:string ->
    bracket_style:string option ->
    close_outer_pattern:bool ->
    (Mode.Stream.t -> int -> string option) ->
    state Mode.t
  (** Shared context and literal engine for SPARQL and Turtle. *)
end
