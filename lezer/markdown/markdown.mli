(** A configurable incremental CommonMark parser from [@lezer/markdown]. All
    positions and columns indexed into text use UTF-16 code units. *)

module Element = Element

type t
type markdown_parser = t
type config
type extension = Config of config | Extensions of extension list
type node_spec
type block_parser
type inline_parser
type block_context
type inline_context
type line
type leaf_block
type delimiter_type

type block_result =
  | No_match
  | Parsed
  | Composite
      (** [Parsed] means the callback consumed the block and advanced past its
          last line. [Composite] means parsing should continue on the same line
          after the start of a new composite block. *)

type leaf_block_parser = {
  next_line : block_context -> line -> leaf_block -> bool;
  finish : block_context -> leaf_block -> bool;
}

val parser : t
(** The default CommonMark parser. *)

val as_parser : t -> Lezer_common.Parser.t
(** The stable Lezer parser identity for this configuration. *)

val configure : t -> extension -> t
val node_set : t -> Lezer_common.Node_set.t

val parse_inline :
  t -> Lezer_common.Input.Text.t -> offset:int -> Element.t list

val config :
  ?props:Lezer_common.Node_type.prop_source list ->
  ?define_nodes:node_spec list ->
  ?parse_block:block_parser list ->
  ?parse_inline:inline_parser list ->
  ?remove:string list ->
  ?wrap:Lezer_common.Parser.parse_wrapper ->
  unit ->
  extension

val node :
  ?block:bool ->
  ?composite:(block_context -> line -> int -> bool) ->
  ?style:Codemirror_ml_lezer_highlight.Highlight.Tag.t list ->
  ?styles:(string * Codemirror_ml_lezer_highlight.Highlight.Tag.t list) list ->
  string ->
  node_spec

val inline_parser :
  ?before:string ->
  ?after:string ->
  string ->
  (inline_context -> int -> int -> int) ->
  inline_parser
(** A callback receives a UTF-16 code unit and its absolute position. Return
    [-1] to decline, or the first position following consumed content. *)

val block_parser :
  ?before:string ->
  ?after:string ->
  ?parse:(block_context -> line -> block_result) ->
  ?leaf:(block_context -> leaf_block -> leaf_block_parser option) ->
  ?end_leaf:(block_context -> line -> leaf_block -> bool) ->
  string ->
  block_parser

module Delimiter_type : sig
  type t = delimiter_type

  val create : ?resolve:string -> ?mark:string -> unit -> t
end

module Inline_context : sig
  type t = inline_context
  type delimiter = { from : int; to_ : int; type_ : delimiter_type }

  val text : t -> Lezer_common.Input.Text.t

  val regexp_text : t -> Codemirror_regexp.Utf16.t
  (** The cached regular expression subject for the current inline text. *)

  val offset : t -> int
  val char : t -> int -> int
  val end_ : t -> int
  val slice : t -> from:int -> to_:int -> Lezer_common.Input.Text.t
  val parser : t -> markdown_parser
  val skip_space : t -> int -> int
  val elt : ?children:Element.t list -> t -> string -> int -> int -> Element.t
  val tree_elt : Lezer_common.Tree.t -> int -> Element.t
  val add_element : t -> Element.t -> int

  val add_delimiter :
    t ->
    delimiter_type ->
    from:int ->
    to_:int ->
    open_:bool ->
    close:bool ->
    int

  val has_open_link : t -> bool
  val find_opening_delimiter : t -> delimiter_type -> int option
  val take_content : t -> int -> Element.t list
  val get_delimiter_at : t -> int -> delimiter option
  val link_start : delimiter_type
  val image_start : delimiter_type
  val emphasis_asterisk : delimiter_type
  val emphasis_underscore : delimiter_type
end

module Line : sig
  type t = line

  val text : t -> Lezer_common.Input.Text.t
  val base_indent : t -> int
  val base_pos : t -> int
  val pos : t -> int
  val indent : t -> int
  val next : t -> int
  val markers : t -> Element.t list
  val skip_space : t -> int -> int
  val count_indent : ?from:int -> ?indent:int -> t -> int -> int
  val find_column : t -> int -> int
  val move_base : t -> int -> unit
  val move_base_column : t -> int -> unit
  val add_marker : t -> Element.t -> unit
  val scrub : t -> Lezer_common.Input.Text.t
end

module Leaf_block : sig
  type t = leaf_block

  val start : t -> int
  val content : t -> Lezer_common.Input.Text.t
  val parsers : t -> leaf_block_parser list

  val has_parser : t -> (block_context -> t -> leaf_block_parser option) -> bool
  (** Check whether a parser from the given factory is observing this leaf. *)
end

module Block_context : sig
  type t = block_context

  val parser : t -> markdown_parser
  val line_start : t -> int
  val depth : t -> int
  val parent_type : t -> int option -> string
  val parent_node_type : t -> int option -> Lezer_common.Node_type.t
  val prev_line_end : t -> int
  val next_line : t -> bool
  val peek_line : t -> Lezer_common.Input.Text.t
  val start_composite : t -> string -> value:int -> from:int -> unit
  val elt : ?children:Element.t list -> t -> string -> int -> int -> Element.t
  val tree_elt : Lezer_common.Tree.t -> int -> Element.t
  val add_element : t -> Element.t -> unit
  val add_leaf_element : t -> leaf_block -> Element.t -> unit
end
