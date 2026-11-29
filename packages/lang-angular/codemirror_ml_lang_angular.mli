(** The local Angular template grammar and its syntax highlighting. *)

val content_parser : unit Lezer_lr.Parse.t
(** Parses Angular template text with the [Content] top rule. *)

val attribute_parser : unit Lezer_lr.Parse.t
(** Parses an Angular attribute with the [Attribute] top rule. *)
