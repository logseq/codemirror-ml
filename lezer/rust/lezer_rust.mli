(** The Lezer Rust 1.0.3 grammar and syntax highlighting. *)

val parser : unit Lezer_lr.Parse.t
(** The parser's default top rule is [SourceFile]. *)
