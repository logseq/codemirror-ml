open Codemirror_ml_language

val data : Language.data_facet
val commonmark_props : Lezer_common.Node_type.prop_source list
val extended_props : Lezer_common.Node_type.prop_source list
val header_indent : Codemirror_ml_state.Extension.t

type code_language =
  | Language of Language.t
  | Description of {
      support : unit -> Language.Support.t option;
      load : unit -> Parse_context.readiness;
    }

type code_languages = Codemirror_ml_state.Utf16.t -> code_language option

val get_code_parser :
  ?code_languages:code_languages ->
  ?default_code_language:Language.t ->
  Codemirror_ml_state.Utf16.t ->
  Lezer_common.Parser.t option
(** Look up only the first word of a fence's info string. Start deferred
    descriptions on demand so the parse worker can revisit the range. *)

module Descriptions
    (Text : Language.Description.Text with type t = Codemirror_ml_state.Utf16.t)
    (Async : Language.Description.Async) : sig
  module Description : module type of struct
    include Language.Description.Make (Text) (Async)
  end

  val of_description :
    ?on_error:('error -> exn) ->
    (Language.Support.t, 'error) Description.t ->
    code_language

  val of_list :
    ?on_error:('error -> exn) ->
    (Language.Support.t, 'error) Description.t list ->
    code_languages
  (** Match names and aliases using the same fuzzy lookup as CodeMirror. *)
end
