(** Mixed-language parse wrappers. *)

type overlay_selection = Skip | Include | Range of Range.t

type overlay =
  | Ranges of Range.t list
  | Predicate of (Syntax_node.t -> overlay_selection)

type nested_parse = {
  parser : Parser.t;
  overlay : overlay option;
  bracketed : bool;
}

val parse_mixed :
  (Syntax_node.t -> Input.t -> nested_parse option) -> Parser.parse_wrapper
(** Scans the completed outer tree for nested parses and mounts their results.
    With no overlay, the nested parse replaces the host in regular traversal.
    [Ranges] specifies absolute document ranges. [Predicate] selects ranges from
    descendants that are outside other nested parses. [Include] selects the
    entire descendant, and [Range] selects an absolute document range. Stored
    mount ranges are relative to the host. *)
