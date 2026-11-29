(** The Lezer JavaScript 1.5.7 grammar and syntax highlighting. *)

type context
(** The parser's newline tracker state. *)

val parser : context Lezer_lr.Parse.t
(** Defaults to [Script]. Use [Lezer_lr.Parse.configure] with ["jsx"], ["ts"],
    or ["ts jsx"] for dialect selection. Use ["SingleExpression"] or
    ["SingleClassItem"] to change the top rule. *)
