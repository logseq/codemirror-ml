(* Adapted from @xiechao/codemirror-lang-handlebars 1.0.4 at
   2fb5a13e1c2298bbca6cda67ab47b749b2ff9d7a. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Parse = Lezer_lr.Parse

let highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("{{ }}", [ tag_name ]);
        ("BIHelper", [ keyword ]);
        ("Escape!", [ annotation ]);
        ("BlockComment OnelineComment", [ comment ]);
        ("Number", [ number ]);
        ("Bool", [ bool ]);
        ("String", [ string ]);
        ("Identifier", [ variable_name ]);
        ("~", [ atom ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Handlebars: invalid highlight selector"

let track_newline =
  Lezer_lr.Stack.tracker ~start:false ~strict:false
    ~shift:(fun context term _ _ ->
      if term = Parser_data.block_comment || term = Parser_data.spaces then
        context
      else term = Parser_data.newline)
    ()

let tag_language =
  let data =
    let open Language.Data in
    let block =
      { opening = Input.Text.of_utf8 "{{!--"; closing = Input.Text.of_utf8 "--}}" }
    in
    set comment_tokens { line = None; block = Some block } empty
  in
  match Parse.deserialize (Parser_data.spec ~track_newline ~highlighting ()) with
  | Ok parser -> Language.Lr_language.define ~name:"handlebars" ~language_data:data parser
  | Error message -> failwith ("Invalid Handlebars parser tables: " ^ message)

let default_base = lazy (Codemirror_ml_lang_html.html ())

let handlebars ?base () =
  let base = match base with Some base -> base | None -> Lazy.force default_base in
  let parser = Language.parser (Language.Support.language base) in
  let overlay node =
    if Syntax_node.name node = "Text" then Mix.Include else Mix.Skip
  in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        if Node_type.is_top (Syntax_node.node_type node) then
          Some { Mix.parser; overlay = Some (Mix.Predicate overlay); bracketed = false }
        else None)
  in
  let language = Language.Lr_language.configure ~wrap tag_language in
  Language.Support.create ~support:(Language.Support.support base)
    (Language.Lr_language.language language)
