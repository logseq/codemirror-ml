(** Parser construction, wrapping, incremental parsing, and full parsing. *)

type t

type create_parse =
  Input.t -> Fragment.t list -> Range.t list -> Partial_parse.t

type parse_wrapper =
  Partial_parse.t ->
  Input.t ->
  Fragment.t list ->
  Range.t list ->
  Partial_parse.t

val create : create_parse -> t
val id : t -> Parser_id.t

val with_wrapper : t -> parse_wrapper -> t
(** Creates a parser with a fresh identity. The wrapper receives the previous
    parser's partial parse and the same input, fragments, and resolved ranges.
    Repeated calls put the most recently added wrapper on the outside. *)

val create_parse : t -> create_parse
(** Starts the concrete parser with already resolved arguments. *)

val start_parse :
  ?fragments:Fragment.t list ->
  ?ranges:Range.t list ->
  t ->
  Input.t ->
  Partial_parse.t
(** Starts an incremental parse. By default, the range covers the entire input.
    Explicit ranges should be sorted, nonempty, and nonoverlapping. An
    explicitly empty list is normalized to a single range from 0 to 0. The
    returned tree starts at the first range's start. *)

val parse :
  ?fragments:Fragment.t list -> ?ranges:Range.t list -> t -> Input.t -> Tree.t
(** Runs the parse to completion. *)
