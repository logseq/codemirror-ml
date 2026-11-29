module Attributes : Map.S with type key = string

type tag = {
  tag : string;
  attrs : (string Attributes.t -> bool) option;
  parser : Lezer_common.Parser.t;
}

type attribute = {
  name : string;
  tag_name : string option;
  parser : Lezer_common.Parser.t;
}

val configure_nesting :
  ?tags:tag list ->
  ?attributes:attribute list ->
  unit ->
  Lezer_common.Parser.parse_wrapper
