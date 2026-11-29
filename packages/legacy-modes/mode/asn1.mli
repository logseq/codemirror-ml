(** ASN.1 stream mode from CodeMirror Legacy Modes 6.5.5. *)

type state

val asn1 :
  ?keywords:Mode.Text.t list ->
  ?cmip_verbs:Mode.Text.t list ->
  ?compare_types:Mode.Text.t list ->
  ?status:Mode.Text.t list ->
  ?tags:Mode.Text.t list ->
  ?storage:Mode.Text.t list ->
  ?modifier:Mode.Text.t list ->
  ?access_types:Mode.Text.t list ->
  ?multi_line_strings:bool ->
  unit ->
  state Mode.t
(** Each supplied word list replaces the default for that category, including an
    empty list. The first matching category wins in the order shown. Both values
    of [multi_line_strings] enable multiline strings, as in 6.5.5. The mode
    supplies line comments and an indent-on-input predicate for braces. *)
