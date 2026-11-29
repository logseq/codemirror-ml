(** Tree-independent highlighting from [@lezer/highlight]. *)

module Tag : sig
  type t

  val define :
    ?name:string -> ?parent:t -> unit -> (t, [ `Modified_parent ]) result
  (** Define a fresh root tag or a subtype of an unmodified tag. Anonymous tags
      display as ["?"]. Names have no effect on identity. *)

  val define_modifier : ?name:string -> unit -> t -> t
  (** Each call creates a fresh modifier. Applying modifiers to a tag is
      idempotent and order-independent and returns an interned tag. *)

  val equal : t -> t -> bool
  val compare : t -> t -> int
  val to_string : t -> string

  val specificity : t -> t list
  (** Starts with the tag itself. For each base from the most specific to its
      ancestors, lists modifier subsets in descending cardinality and breaks
      ties by the modifiers' definition order. *)
end

module Tags : sig
  val comment : Tag.t
  val line_comment : Tag.t
  val block_comment : Tag.t
  val doc_comment : Tag.t
  val name : Tag.t
  val variable_name : Tag.t
  val type_name : Tag.t
  val tag_name : Tag.t
  val property_name : Tag.t
  val attribute_name : Tag.t
  val class_name : Tag.t
  val label_name : Tag.t
  val namespace : Tag.t
  val macro_name : Tag.t
  val literal : Tag.t
  val string : Tag.t
  val doc_string : Tag.t
  val character : Tag.t
  val attribute_value : Tag.t
  val number : Tag.t
  val integer : Tag.t
  val float : Tag.t
  val bool : Tag.t
  val regexp : Tag.t
  val escape : Tag.t
  val color : Tag.t
  val url : Tag.t
  val keyword : Tag.t
  val self : Tag.t
  val null : Tag.t
  val atom : Tag.t
  val unit : Tag.t
  val modifier : Tag.t
  val operator_keyword : Tag.t
  val control_keyword : Tag.t
  val definition_keyword : Tag.t
  val module_keyword : Tag.t
  val operator : Tag.t
  val deref_operator : Tag.t
  val arithmetic_operator : Tag.t
  val logic_operator : Tag.t
  val bitwise_operator : Tag.t
  val compare_operator : Tag.t
  val update_operator : Tag.t
  val definition_operator : Tag.t
  val type_operator : Tag.t
  val control_operator : Tag.t
  val punctuation : Tag.t
  val separator : Tag.t
  val bracket : Tag.t
  val angle_bracket : Tag.t
  val square_bracket : Tag.t
  val paren : Tag.t
  val brace : Tag.t
  val content : Tag.t
  val heading : Tag.t
  val heading1 : Tag.t
  val heading2 : Tag.t
  val heading3 : Tag.t
  val heading4 : Tag.t
  val heading5 : Tag.t
  val heading6 : Tag.t
  val content_separator : Tag.t
  val list : Tag.t
  val quote : Tag.t
  val emphasis : Tag.t
  val strong : Tag.t
  val link : Tag.t
  val monospace : Tag.t
  val strikethrough : Tag.t
  val inserted : Tag.t
  val deleted : Tag.t
  val changed : Tag.t
  val invalid : Tag.t
  val meta : Tag.t
  val document_meta : Tag.t
  val annotation : Tag.t
  val processing_instruction : Tag.t
  val definition : Tag.t -> Tag.t
  val constant : Tag.t -> Tag.t
  val function_ : Tag.t -> Tag.t
  val standard : Tag.t -> Tag.t
  val local : Tag.t -> Tag.t
  val special : Tag.t -> Tag.t
end

val tag_highlighter :
  ?all:'a ->
  ?usable:('a -> bool) ->
  (Tag.t list * 'a) list ->
  Tag.t list ->
  'a list
(** Compile tag associations to a reusable matcher. A later association replaces
    an earlier association for the same tag. Every input tag contributes its
    first usable match in specificity order. The result preserves input order
    and duplicates, preceded by [all] if present. [usable] defaults to accepting
    every binding. *)

val tag_class_highlighter :
  ?all:string -> (Tag.t list * string) list -> Tag.t list -> string option
(** The class-string form of Lezer's [tagHighlighter]. Empty associations are
    skipped. An explicitly empty [all] is returned only when no class matches.
*)

val class_highlighter : Tag.t list -> string option
(** Stable external classes supplied by Lezer's [classHighlighter]. *)
