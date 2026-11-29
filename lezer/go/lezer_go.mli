(** The pinned Go grammar with contextual semicolon insertion and highlighting. *)

val parser : bool Lezer_lr.Parse.t
(** Parses [SourceFile]. The context records whether the prior token permits
    implicit semicolon insertion. *)
