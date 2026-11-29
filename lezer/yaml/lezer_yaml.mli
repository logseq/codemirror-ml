(** The raw Lezer YAML parser, including upstream highlight tags. *)

type context

val parser : context Lezer_lr.Parse.t
