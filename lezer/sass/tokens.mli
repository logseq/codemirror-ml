open Lezer_lr

type indent_context

val track_indent : indent_context Stack.tracker
val indentation : indent_context Stack.t Token.t
val descendant : indent_context Stack.t Token.t
val interpolation_end : indent_context Stack.t Token.t
val unit_token : indent_context Stack.t Token.t
val identifiers : indent_context Stack.t Token.t
val spaces : indent_context Stack.t Token.t
val comments : indent_context Stack.t Token.t
val indented_mixins : indent_context Stack.t Token.t
