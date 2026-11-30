(** Native HAML and Slim template highlighting. *)

val haml_language : Codemirror_ml_language.Language.t
(** Highlight HAML syntax and embedded Ruby without an HTML overlay. *)

val haml :
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Highlight HAML and parse embedded markup using the base (HTML by default).
*)

val slim_language : Codemirror_ml_language.Language.t
(** Highlight Slim syntax and embedded Ruby without an HTML overlay. *)

val slim :
  ?base:Codemirror_ml_language.Language.Support.t ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Highlight Slim and its JavaScript and CSS filters. Embedded markup uses the
    base language (HTML by default). *)
