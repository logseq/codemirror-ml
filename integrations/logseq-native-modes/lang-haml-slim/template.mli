(** Shared native syntax-tree construction and embedded region scanning. *)

type line
type mark = Tag | Attribute | Keyword | Marker | Comment
type body = Comments | Text | Html | Ruby | Javascript | Css | Markdown | Scss
type action = Finish | Indented of body | Following_text of int | Ruby_line

val peek : ?offset:int -> line -> char -> bool
val at_end : line -> bool
val column : line -> int
val starts : line -> string -> bool

val mark : line -> mark -> int -> unit
(** Emit a mark consuming the given number of UTF-16 code units. *)

val rest : line -> mark -> unit
val spaces : line -> unit
val name_length : ?namespace:bool -> line -> offset:int -> int
val name : line -> offset:int -> length:int -> string
val selectors : line -> unit
val attributes : bare:bool -> line -> unit
val ruby_value : line -> unit
val html : line -> unit

val language :
  ?after_group:(line -> action) ->
  name:string ->
  comment:string ->
  (line -> action) ->
  Codemirror_ml_language.Language.t

val with_html :
  ?code_languages:Codemirror_ml_lang_markdown.code_languages ->
  Codemirror_ml_language.Language.t ->
  Codemirror_ml_language.Language.Support.t option ->
  Codemirror_ml_language.Language.Support.t
