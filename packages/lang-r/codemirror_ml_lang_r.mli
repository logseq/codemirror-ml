(** Native R syntax highlighting using the pinned [lezer-r] grammar. *)

val r_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The R parser with semantic highlighting. Parser positions are UTF-16 code
    units. Syntax coverage follows the pinned upstream grammar. *)

val r : unit -> Codemirror_ml_language.Language.Support.t
(** Editor language support for R. *)
