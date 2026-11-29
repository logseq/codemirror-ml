(** The pinned [@lezer/xml] 1.0.6 grammar and highlighting properties. *)

type context
(** Immutable stack of open element names used by XML error recovery. *)

val parser : context Lezer_lr.Parse.t
