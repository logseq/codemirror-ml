(** Compiled node selectors for syntax highlighting. *)

module Tag = Highlight.Tag

type style = { tags : Tag.t list; opaque : bool; inherit_ : bool }
type error = Invalid_path of string | Invalid_json_string of string

val style_tags :
  (string * Tag.t list) list -> (Lezer_common.Node_type.prop_source, error) result
(** Compile the entries of a JavaScript-style selector object. Repeated keys
    keep their first insertion position and take the last supplied value.
    Space-separated paths target a node and optionally its direct ancestors.
    The [*] ancestor matches any named node, [!] stops highlighting
    descendants, and a trailing [/...] propagates tags to descendants. Names
    can also be written as JSON strings.

    Selectors and node names use UTF-8, extended with the WTF-8 encoding for
    lone surrogates. A JSON surrogate pair decodes to ordinary UTF-8.
    [Invalid_path] carries the failing space-delimited path.
    [Invalid_json_string] carries the exact lexeme passed to JSON decoding. *)

val get_style_tags : Lezer_common.Syntax_node.t -> style option
val get_cursor_style_tags : Lezer_common.Tree_cursor.t -> style option
