(** The CodeMirror legacy mode for CoffeeScript. *)

type state

val coffee_script : state Mode.t
(** The upstream shallow copy shares bracket alignment between states. *)
