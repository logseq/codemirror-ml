(** External tokenizer bindings from the pinned YAML grammar. *)

type context

val indentation : context Lezer_lr.Stack.tracker
val newlines : context Lezer_lr.Stack.t Lezer_lr.Token.t
val block_mark : context Lezer_lr.Stack.t Lezer_lr.Token.t
val literals : context Lezer_lr.Stack.t Lezer_lr.Token.t
val block_literal : context Lezer_lr.Stack.t Lezer_lr.Token.t
