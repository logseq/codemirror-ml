(** Local parser for Vue template text and attribute syntax. *)

val content_parser : unit Lezer_lr.Parse.t
(** The [Content] top rule for text, entities and interpolations, with Vue
    highlighting and the grammar's isolation properties. *)

val attribute_parser : unit Lezer_lr.Parse.t
(** The [Attribute] top rule for Vue directives and attributes. Shares the
    grammar tables with [content_parser]. *)

type region = Content | Attribute

val template_region :
  Lezer_common.Syntax_node.t -> Lezer_common.Input.t -> region option
(** Select the Vue grammar entry point for an HTML host node. *)

val expression_region : region -> Lezer_common.Syntax_node.t -> bool
(** Whether a node in the given Vue grammar entry point is a JavaScript
    expression. *)
