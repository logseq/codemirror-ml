module State = Codemirror_ml_state
module View = Codemirror_ml_view
module E = View.Editor_view

type fixture = {
  view : E.t;
  move : int -> unit;
  sections : unit -> string list option;
  later : (unit -> unit) -> unit;
  destroy : unit -> unit;
}

type setup = State.Extension.t -> fixture

val cases : (string * (setup -> (unit -> unit) -> unit)) list
val run : setup -> (string -> unit) -> (unit -> unit) -> unit
