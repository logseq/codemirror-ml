(** CodeMirror VBScript stream parsers. *)

type state

val vb_script : state Mode.t

val vb_script_asp : state Mode.t
(** Includes the Classic ASP objects and members recognized by upstream. *)
