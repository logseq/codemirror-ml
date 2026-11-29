(** Legacy XML and HTML stream parsers. *)

type state
type configuration = Xml | Html
type current_tag = { name : Mode.Text.t; close : bool }
type mode = { parser : state Mode.t; configuration : configuration }

val mk_xml :
  ?html_mode:bool ->
  ?auto_self_closers:Mode.Text.t list ->
  ?implicitly_closed:Mode.Text.t list ->
  ?context_grabbers:(Mode.Text.t * Mode.Text.t list) list ->
  ?do_not_indent:Mode.Text.t list ->
  ?allow_unquoted:bool ->
  ?allow_missing:bool ->
  ?allow_missing_tag_name:bool ->
  ?match_closing:bool ->
  ?multiline_tag_indent_past_tag:bool ->
  ?multiline_tag_indent_factor:float ->
  ?align_cdata:bool ->
  unit ->
  mode
(** Create a parser with XML or HTML defaults. A supplied table replaces its
    default. The self-closer, implicit-close and context-grabbing tables are
    looked up with lowercased tag names. The indentation suppression table is
    looked up with the original spelling. *)

val xml : state Mode.t
val html : state Mode.t

val skip_attribute : state -> unit
(** Continue parsing after an externally consumed attribute value. *)

val xml_current_tag : state -> current_tag option
(** Return the pending named opening tag, when available. *)

val xml_current_context : state -> Mode.Text.t list
(** Return open tag names from outermost to innermost. *)
