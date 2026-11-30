(** Private serialized Lezer tables for the pinned Handlebars grammar. *)

val block_comment : int
val spaces : int
val newline : int

val spec :
  track_newline:bool Lezer_lr.Stack.tracker ->
  highlighting:Lezer_common.Node_type.prop_source ->
  unit ->
  bool Lezer_lr.Parse.spec
