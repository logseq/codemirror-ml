(* Adapted from @ssddanbrown/codemirror-lang-twig 1.1.1, src/index.ts and
   examples/html-mixed-example/editor.mjs at c989fd4f45964eb7e778a65963b1c0d323bafce2.
   Copyright (C) 2026 by Dan Brown, Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Parse = Lezer_lr.Parse

let highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("Identifier", [ variable_name ]);
        ("Boolean", [ bool ]);
        ("String", [ string ]);
        ("Number", [ number ]);
        ("BlockComment", [ block_comment ]);
        ("CodeTag", [ keyword ]);
        ("Comparison", [ compare_operator ]);
        ("Operator", [ operator ]);
        ("Math", [ arithmetic_operator ]);
        ("Function/Identifier", [ function_ (definition variable_name) ]);
        ("Macro/ChainedIdentifier", [ function_ (definition variable_name) ]);
        ("( )", [ paren ]);
        ("{ }", [ brace ]);
        ("{{ }} {% %}", [ meta ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Twig: invalid highlight selector"

let twig_language =
  let parser =
    match Parse.deserialize (Parser_data.spec ()) with
    | Ok parser -> parser
    | Error message -> failwith ("Invalid Twig parser tables: " ^ message)
  in
  let language_data =
    let block : Language.Data.block_comment =
      { opening = Input.Text.of_utf8 "{#"; closing = Input.Text.of_utf8 "#}" }
    in
    Language.Data.set Language.Data.comment_tokens
      { line = None; block = Some block } Language.Data.empty
  in
  parser
  |> Parse.configure ~props:[ highlighting ]
  |> Language.Lr_language.define ~name:"twig" ~language_data

let twig ?base () =
  match base with
  | None -> Language.Support.create (Language.Lr_language.language twig_language)
  | Some base ->
      let parser = Language.parser (Language.Support.language base) in
      let overlay node =
        if Syntax_node.name node = "PlainText" then Mix.Include else Mix.Skip
      in
      let wrap =
        Mix.parse_mixed (fun node _ ->
            if Node_type.is_top (Syntax_node.node_type node) then
              Some { Mix.parser; overlay = Some (Mix.Predicate overlay); bracketed = false }
            else None)
      in
      let language = Language.Lr_language.configure ~wrap twig_language in
      Language.Support.create ~support:(Language.Support.support base)
        (Language.Lr_language.language language)
