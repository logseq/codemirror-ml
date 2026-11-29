type context

val track_indent : context Lezer_lr.Stack.tracker
val legacy_print : context Lezer_lr.Stack.t Lezer_lr.Token.t
val indentation : context Lezer_lr.Stack.t Lezer_lr.Token.t
val newlines : context Lezer_lr.Stack.t Lezer_lr.Token.t
val strings : context Lezer_lr.Stack.t Lezer_lr.Token.t
