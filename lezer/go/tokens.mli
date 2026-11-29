(** Contextual insertion of implicit Go semicolons. *)

val semicolon : bool Lezer_lr.Stack.t Lezer_lr.Token.t
val track_tokens : bool Lezer_lr.Stack.tracker
