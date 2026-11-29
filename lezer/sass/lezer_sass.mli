(** The Lezer Sass 1.1.0 grammar and syntax highlighting. *)

type indent_context

val parser : indent_context Lezer_lr.Parse.t
(** Defaults to SCSS with top rule [StyleSheet]. Configure dialect [indented]
    for the original whitespace-sensitive syntax, or top rule [Styles] for
    individual style statements. *)
