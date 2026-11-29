(** The Lezer C++ 1.1.6 grammar and syntax highlighting. *)

val parser : unit Lezer_lr.Parse.t
(** The shared incremental parser with [Program] as its top rule. *)
