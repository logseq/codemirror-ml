(** The [@lezer/html] 1.3.13 grammar and mixed-content parser configuration. *)

type context
(** The element stack maintained by the HTML grammar. *)

val parser : context Lezer_lr.Parse.t
(** The raw HTML parser. [Lezer_lr.Parse.configure] accepts the [noMatch] and
    [selfClosing] dialects and can install [configure_nesting] as its wrapper.
*)

module Attributes : Map.S with type key = string
(** Source-spelled attribute names and values in UTF-8, with WTF-8 for isolated
    surrogates. Duplicate names take the last value. Boolean attributes have an
    empty value and quoted values exclude their quotes. *)

type tag = {
  tag : string;
  attrs : (string Attributes.t -> bool) option;
  parser : Lezer_common.Parser.t;
}
(** A parser for the content of a tag. The optional predicate selects it using
    the opening tag's attributes. *)

type attribute = {
  name : string;
  tag_name : string option;
  parser : Lezer_common.Parser.t;
}
(** A parser for an attribute's value. [None] or an empty [tag_name] applies the
    rule to every tag. *)

val configure_nesting :
  ?tags:tag list ->
  ?attributes:attribute list ->
  unit ->
  Lezer_common.Parser.parse_wrapper
(** Configure mixed-language parsing with source-spelled, case-sensitive names.
    Matching rules are tried in list order. Script, style, and textarea content
    is mounted directly and bracketed. Other tags and attributes use overlays
    that exclude their delimiters. *)
