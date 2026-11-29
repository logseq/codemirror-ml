(** The Lezer Java 1.2.1 grammar and syntax highlighting. *)

val parser : unit Lezer_lr.Parse.t
(** Defaults to [Program]. Use [Lezer_lr.Parse.configure] with [ClassContent] to
    parse a member list. *)
