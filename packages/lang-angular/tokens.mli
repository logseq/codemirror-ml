(** External tokenizers for the Angular template grammar. *)

val text : unit Lezer_lr.Stack.t Lezer_lr.Token.t
val attr_single : unit Lezer_lr.Stack.t Lezer_lr.Token.t
val attr_double : unit Lezer_lr.Stack.t Lezer_lr.Token.t
val script_attr_single : unit Lezer_lr.Stack.t Lezer_lr.Token.t
val script_attr_double : unit Lezer_lr.Stack.t Lezer_lr.Token.t
