(** Swift stream mode from CodeMirror Legacy Modes 6.5.5. *)

type state

val swift : state Mode.t
(** Copies preserve upstream's shared parenthesis depth for any interpolation
    that is already open at copy time. *)
