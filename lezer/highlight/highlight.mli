(** Backend-neutral port of [@lezer/highlight] 1.2.5.

    Tree and text offsets are UTF-16 code-unit positions. *)

module Tag : sig
  type t

  val define :
    ?name:string -> ?parent:t -> unit -> (t, [ `Modified_parent ]) result
  (** Define a fresh tag. Anonymous tags display as ["?"]. *)

  val define_modifier : ?name:string -> unit -> t -> t
  (** Create an idempotent modifier. Applying several modifiers to a tag
      commutes and returns the same tag identity. *)

  val equal : t -> t -> bool
  val compare : t -> t -> int
  val to_string : t -> string

  val specificity : t -> t list
  (** The tag and its ancestors in the exact order used for style fallback. This
      enumeration includes every modifier subset. Compiled highlighters match
      their registered bindings without building this list. *)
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

type style = { tags : Tag.t list; opaque : bool; inherit_ : bool }
type style_error = Invalid_path of string | Invalid_json_string of string

val style_tags :
  (string * Tag.t list) list ->
  (Lezer_common.Node_type.prop_source, style_error) result
(** Compile ordered selector/tag pairs into a node property source. Attach the
    source when defining a node type or extending a grammar's node set.
    Selectors and node names use WTF-8, which preserves lone UTF-16 surrogates
    from upstream JavaScript strings. *)

val get_style_tags : Lezer_common.Syntax_node.t -> style option
(** The first matching rule for the node, including its context and mode. *)

val get_cursor_style_tags : Lezer_common.Tree_cursor.t -> style option
(** Look up the rule at the cursor's current position without moving it. *)

module Highlighter : sig
  type t

  val make :
    ?scope:(Lezer_common.Node_type.t -> bool) ->
    style:(Tag.t list -> string option) ->
    unit ->
    t
  (** Adapt a custom class callback. [scope] is evaluated at language tops. The
      callback receives [[]] for a node without a matching rule. *)

  val style : t -> Tag.t list -> string option
  (** Run the style callback directly. Tree scope is irrelevant to this call. *)

  val scope : t -> (Lezer_common.Node_type.t -> bool) option
  (** The optional predicate used at language tops. *)

  val of_tags :
    ?scope:(Lezer_common.Node_type.t -> bool) ->
    ?all:string ->
    (Tag.t list * string) list ->
    t
  (** Compile class associations. Class order and duplicates are preserved and
      empty bindings are skipped when looking for a match. [all], when nonempty,
      is a prefix applied in addition to matching classes. If no tag matches,
      the callback returns [all] as supplied, including an empty string. *)

  val class_ : t
  (** External classes from the upstream [classHighlighter]. *)
end

val tag_highlighter :
  ?all:'a ->
  ?usable:('a -> bool) ->
  (Tag.t list * 'a) list ->
  Tag.t list ->
  'a list
(** Compile typed presentations for clients such as CodeMirror highlight themes.
    Later bindings win, and each tag contributes its most specific usable match.
*)

val tag_class_highlighter :
  ?all:string -> (Tag.t list * string) list -> Tag.t list -> string option
(** The tag-only class callback for clients without a syntax-tree scope. *)

val class_highlighter : Tag.t list -> string option
(** The tag-only callback of [Highlighter.class_]. *)

val highlight_tree :
  ?from:int ->
  ?to_:int ->
  put_style:(int -> int -> string -> unit) ->
  Lezer_common.Tree.t ->
  Highlighter.t list ->
  unit
(** Stream nonempty styled spans in document order, flushing when the active
    class changes. Bounds default to zero and the tree length. *)

val highlight_code :
  ?from:int ->
  ?to_:int ->
  put_text:(Codemirror_unicode.Utf16.t -> string -> unit) ->
  put_break:(unit -> unit) ->
  Codemirror_unicode.Utf16.t ->
  Lezer_common.Tree.t ->
  Highlighter.t list ->
  unit
(** Stream nonempty text slices and LF callbacks. Unstyled text has class [""]
    and CR is preserved as text. Bounds default to zero and the text length. *)
