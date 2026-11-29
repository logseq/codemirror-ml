open Lezer_lr

val track_newline : bool Stack.tracker
val insert_semicolon : bool Stack.t Token.t
val no_semicolon : bool Stack.t Token.t
val no_semicolon_type : bool Stack.t Token.t
val operator_token : bool Stack.t Token.t
val jsx : bool Stack.t Token.t
