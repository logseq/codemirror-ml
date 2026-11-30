(** Legacy modes for Haxe source and HXML build configuration. *)

type haxe_state
type hxml_state

val haxe : haxe_state Mode.t
val hxml : hxml_state Mode.t
