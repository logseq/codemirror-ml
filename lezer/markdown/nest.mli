(** Mounted code and HTML parsers for Markdown. *)

val parse_code :
  ?code_parser:(Lezer_common.Input.Text.t -> Lezer_common.Parser.t option) ->
  ?html_parser:Lezer_common.Parser.t ->
  unit ->
  Lezer_common.Parser.parse_wrapper
(** The code parser receives the raw UTF-16 fence info, or empty text for
    indented code or an unlabeled fence. The HTML parser handles blocks, inline
    tags and block comments. *)
