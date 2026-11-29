type context

val element_context : context Lezer_lr.Stack.tracker
val start_tag : context Lezer_lr.Stack.t Lezer_lr.Token.t
val comment_content : context Lezer_lr.Stack.t Lezer_lr.Token.t
val pi_content : context Lezer_lr.Stack.t Lezer_lr.Token.t
val cdata_content : context Lezer_lr.Stack.t Lezer_lr.Token.t
