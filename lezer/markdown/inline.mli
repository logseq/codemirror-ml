(** Inline Markdown parsing over offsets measured in UTF-16 code units. *)

module Text = Lezer_common.Input.Text

type 'parser t
type delimiter_type

module Delimiter_type : sig
  val create : ?resolve:string -> ?mark:string -> unit -> delimiter_type
  (** Creates a distinct delimiter type. [resolve] names the node wrapping the
      matched contents, and [mark] names the optional nodes for its markers. *)
end

val link_start : delimiter_type
val image_start : delimiter_type
val emphasis_asterisk : delimiter_type
val emphasis_underscore : delimiter_type

type delimiter = { from : int; to_ : int; type_ : delimiter_type }

val text : 'parser t -> Text.t
val regexp_text : 'parser t -> Codemirror_regexp.Utf16.t
val offset : 'parser t -> int
val char : 'parser t -> int -> int
val end_ : 'parser t -> int
val slice : 'parser t -> from:int -> to_:int -> Text.t
val parser : 'parser t -> 'parser
val skip_space : 'parser t -> int -> int

val elt :
  ?children:Element.t list -> 'parser t -> string -> int -> int -> Element.t

val tree_elt : Lezer_common.Tree.t -> int -> Element.t
val add_element : 'parser t -> Element.t -> int

val add_delimiter :
  'parser t ->
  delimiter_type ->
  from:int ->
  to_:int ->
  open_:bool ->
  close:bool ->
  int

val has_open_link : 'parser t -> bool
val find_opening_delimiter : 'parser t -> delimiter_type -> int option
val take_content : 'parser t -> int -> Element.t list
val get_delimiter_at : 'parser t -> int -> delimiter option

val space : int -> bool
(** Markdown space, tab, line feed, or carriage return. *)

val is_punctuation : Text.t -> bool
(** Tests for any Unicode punctuation or symbol. *)

val is_space_or_empty : Text.t -> bool
(** Tests for empty text or any ECMAScript whitespace character. *)

val parse_url :
  Text.t ->
  start:int ->
  offset:int ->
  [ `Found of Element.t | `Invalid | `Incomplete ]

val parse_link_title :
  Text.t ->
  start:int ->
  offset:int ->
  [ `Found of Element.t | `Invalid | `Incomplete ]

val parse_link_label :
  Text.t ->
  start:int ->
  offset:int ->
  require_non_ws:bool ->
  [ `Found of Element.t | `Invalid | `Incomplete ]

val defaults : (string * ('a t -> int -> int -> int)) list

val parse :
  parser:'parser ->
  node_id:('parser -> string -> int) ->
  ('parser t -> int -> int -> int) list ->
  Text.t ->
  offset:int ->
  Element.t list
