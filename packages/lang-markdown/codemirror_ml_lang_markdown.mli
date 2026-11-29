(** Editor support for [@codemirror/lang-markdown] v6.5.3. *)

open Codemirror_ml_language
module Commands = Commands
module Paste = Paste

val commonmark_parser : Lezer_markdown.t
(** The CommonMark parser configured with editor properties. *)

val extended_parser : Lezer_markdown.t
(** A parser with GFM, subscript, superscript, and emoji syntax. *)

val commonmark_language : Language.t

val markdown_language : Language.t
(** CommonMark with GFM, subscript, superscript, and emoji syntax. *)

type code_language =
  | Language of Language.t
  | Description of {
      support : unit -> Language.Support.t option;
      load : unit -> Parse_context.readiness;
    }

type code_languages = Codemirror_ml_state.Utf16.t -> code_language option

type default_code_language =
  [ `Language of Language.t | `Support of Language.Support.t ]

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
end

val markdown :
  ?base:Lezer_markdown.t ->
  ?extensions:Lezer_markdown.extension list ->
  ?code_languages:code_languages ->
  ?default_code_language:default_code_language ->
  ?add_keymap:bool ->
  ?complete_html_tags:bool ->
  ?paste_url_as_link:bool ->
  ?html_tag_language:Language.Support.t ->
  unit ->
  Language.Support.t
(** Defaults to CommonMark with HTML overlays, Markdown key bindings, HTML tag
    completion, and URL paste handling. To customize [base], start from
    [commonmark_parser] or [extended_parser] to retain the editor properties.
    Use [extensions] to configure the selected base. *)

val insert_newline_continue_markup_command :
  ?non_tight_lists:bool -> unit -> Codemirror_ml_state.Editor_state.command

val insert_newline_continue_markup : Codemirror_ml_state.Editor_state.command
val delete_markup_backward : Codemirror_ml_state.Editor_state.command
val markdown_keymap : Codemirror_ml_view.Keymap.state_binding list
val paste_url_as_link : Codemirror_ml_state.Extension.t
