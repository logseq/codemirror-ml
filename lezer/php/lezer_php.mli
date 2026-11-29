(** The Lezer PHP 1.0.6 grammar and syntax highlighting. *)

val parser : unit Lezer_lr.Parse.t
(** Defaults to [Template], which recognizes PHP opening and closing tags.
    Configure the top rule to [Program] for PHP without an opening tag. *)
