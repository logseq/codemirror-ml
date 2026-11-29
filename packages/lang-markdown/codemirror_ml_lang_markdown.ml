(* Ported from @codemirror/lang-markdown src/index.ts and src/markdown.ts at
   7c1d1986d689b603d4e65e2b578a008321e764b4.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_state
open Codemirror_ml_language
module Autocomplete = Codemirror_ml_autocomplete
module Html = Codemirror_ml_lang_html
module Keymap = Codemirror_ml_view.Keymap
module Commands = Commands
module Paste = Paste

type code_language = Markdown.code_language =
  | Language of Language.t
  | Description of {
      support : unit -> Language.Support.t option;
      load : unit -> Parse_context.readiness;
    }

type code_languages = Markdown.code_languages

type default_code_language =
  [ `Language of Language.t | `Support of Language.Support.t ]

module Descriptions = Markdown.Descriptions

let commonmark_parser =
  Lezer_markdown.configure Lezer_markdown.parser
    (Lezer_markdown.config ~props:Markdown.commonmark_props ())

let extended_parser =
  Lezer_markdown.configure commonmark_parser
    (Lezer_markdown.Extensions
       [
         Lezer_markdown.gfm;
         Lezer_markdown.subscript;
         Lezer_markdown.superscript;
         Lezer_markdown.emoji;
         Lezer_markdown.config ~props:Markdown.extended_props ();
       ])

let make_language parser =
  Language.create ~name:"markdown" Markdown.data
    (Lezer_markdown.as_parser parser)

let commonmark_language = make_language commonmark_parser
let markdown_language = make_language extended_parser

let insert_newline_continue_markup_command ?non_tight_lists () =
  Commands.insert_newline_continue_markup_command ~language:markdown_language
    ?non_tight_lists ()

let insert_newline_continue_markup =
  Commands.insert_newline_continue_markup ~language:markdown_language

let delete_markup_backward =
  Commands.delete_markup_backward ~language:markdown_language

let markdown_keymap = Commands.markdown_keymap ~language:markdown_language
let paste_url_as_link = Paste.extension ~language:markdown_language
let html_no_match = lazy (Html.html ~match_closing_tags:false ())

let html_tag_context =
  lazy
    Autocomplete.Completion.
      {
        state =
          Editor_state.create
            ~extensions:(Language.Support.extension (Lazy.force html_no_match))
            ();
        pos = 0;
        activation = Explicit;
        view = None;
        aborted = (fun () -> false);
        on_abort = (fun ~on_doc_change:_ _ -> ());
      }

let html_tag_completion =
  let run host =
    let options =
      lazy
        (let source =
           Html.html_completion_source.Autocomplete.Editor.run host
         in
         match source (Lazy.force html_tag_context) with
         | Autocomplete.Completion.Immediate (Some result) -> result.options
         | _ -> [])
    in
    Html_completion.source (fun () -> Lazy.force options)
  in
  Autocomplete.Editor.bind { run }

let markdown ?(base = commonmark_parser) ?(extensions = []) ?code_languages
    ?default_code_language ?(add_keymap = true) ?(complete_html_tags = true)
    ?paste_url_as_link:(enable_paste = true) ?html_tag_language () =
  let html =
    match html_tag_language with
    | Some support -> support
    | None -> Lazy.force html_no_match
  in
  let html_parser = Language.parser (Language.Support.language html) in
  let default_language, default_support =
    match default_code_language with
    | None -> (None, [])
    | Some (`Language language) -> (Some language, [])
    | Some (`Support support) ->
        ( Some (Language.Support.language support),
          [ Language.Support.support support ] )
  in
  let code_parser =
    match (code_languages, default_language) with
    | None, None -> None
    | _ ->
        Some
          (Markdown.get_code_parser ?code_languages
             ?default_code_language:default_language)
  in
  let wrapper = Lezer_markdown.Nest.parse_code ?code_parser ~html_parser () in
  let parser =
    Lezer_markdown.configure base
      (Lezer_markdown.Extensions
         (extensions @ [ Lezer_markdown.config ~wrap:wrapper () ]))
  in
  let language = make_language parser in
  let keymap =
    if add_keymap then
      [ Precedence.high (Facet.of_ Keymap.keymap markdown_keymap) ]
    else []
  in
  let completion =
    if complete_html_tags then
      [
        Facet.of_ Markdown.data
          (Language.Data.set Autocomplete.Completion.language_data
             html_tag_completion Language.Data.empty);
      ]
    else []
  in
  let support =
    Extension.group
      ([ Language.Support.support html; Markdown.header_indent ]
      @ (if enable_paste then [ paste_url_as_link ] else [])
      @ default_support @ keymap @ completion)
  in
  Language.Support.create ~support language
