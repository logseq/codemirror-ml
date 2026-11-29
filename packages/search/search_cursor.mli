(** Bounded literal search over UTF-16 text. *)
type string_match = { span : Search_text.span; precise : bool }
(** A match in the original document. [precise] is false when a boundary covers
    extra source content because of a normalization expansion. *)

type t

val create :
  nfkd:(Search_text.t -> Search_text.t) ->
  ?normalize:(Search_text.t -> Search_text.t) ->
  ?test:(string_match -> bool) ->
  ?from:int ->
  ?to_:int ->
  query:Search_text.t ->
  Search_text.t ->
  t
(** Applies [nfkd] and then the optional [normalize] to the entire query and to
    each source code point separately. Source bounds are half-open and may split
    a surrogate pair. Raises [Invalid_argument] unless
    [0 <= from <= to_ <= Search_text.length doc]. A normalized empty query
    yields no matches. [test] may reject an individual candidate. *)

val next : t -> string_match option
(** Discards the partial matches that overlap the last returned match. *)

val next_overlapping : t -> string_match option
(** Retains overlapping partial matches. Like [next], advances to the next
    source code point after accepting a match. *)
