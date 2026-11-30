(** Native and Melange highlighting for the shared Clojure, ClojureScript,
    and EDN reader syntax. The parser recovers from incomplete forms and
    reports UTF-16 offsets. *)

val clojure_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The language definition with Clojure reader highlighting. *)

val clojure : unit -> Codemirror_ml_language.Language.Support.t
(** Create editor language support. The same provider handles all reader
    dialects. Set the dialect's name or alias at the application boundary. *)
