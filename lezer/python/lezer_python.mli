(** The Lezer Python 1.1.20 grammar and syntax highlighting. *)

type context
(** The parser's immutable indentation, bracket and string context. *)

val parser : context Lezer_lr.Parse.t
(** Parses a [Script]. Use [Lezer_lr.Parse.configure] to add node properties,
    enable strict parsing, or configure a parse wrapper. *)
