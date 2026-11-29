(** Legacy JavaScript, TypeScript, JSON and JSON-LD stream parsers. *)

type state

val javascript : state Mode.t
val json : state Mode.t
val jsonld : state Mode.t
val typescript : state Mode.t
