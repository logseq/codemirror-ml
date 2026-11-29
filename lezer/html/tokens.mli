type context

val element_context : context Lezer_lr.Stack.tracker
val tag_start : context Lezer_lr.Stack.t Lezer_lr.Token.t
val comment_content : context Lezer_lr.Stack.t Lezer_lr.Token.t
val end_tag : context Lezer_lr.Stack.t Lezer_lr.Token.t
val script_tokens : context Lezer_lr.Stack.t Lezer_lr.Token.t
val style_tokens : context Lezer_lr.Stack.t Lezer_lr.Token.t
val textarea_tokens : context Lezer_lr.Stack.t Lezer_lr.Token.t
