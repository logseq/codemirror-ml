(** Serialized tables for the pinned Fig Bash grammar. *)

val spec :
  highlighting:Lezer_common.Node_type.prop_source -> unit -> unit Lezer_lr.Parse.spec
