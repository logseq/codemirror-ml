(** Private serialized R grammar descriptor. *)

val spec :
  highlighting:Lezer_common.Node_type.prop_source ->
  unit ->
  unit Lezer_lr.Parse.spec
