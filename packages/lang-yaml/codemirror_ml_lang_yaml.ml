(* Adapted from @codemirror/lang-yaml 6.1.3, src/yaml.ts, at
   1a5b4f7d1e5692181aa55c2dbad94da07b8ed944.
   Copyright (C) 2024 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Data = Language.Data
module Context = Indent.Indent_context
module Tree_context = Indent.Tree_indent_context
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let stream_indent cx =
  let pos = Tree_context.pos cx in
  let context = Tree_context.context cx in
  let column = Context.column ~bias:After context in
  let line_indent = Context.line_indent ~bias:After context in
  let rec before node =
    let from = Syntax_node.from node and to_ = Syntax_node.to_ node in
    if to_ < pos then None
    else
      let continue () = Option.bind (Syntax_node.parent node) before in
      match Syntax_node.name node with
      | "BlockLiteralContent" when from < to_ ->
          Some (Tree_context.base_indent_for cx node)
      | "BlockLiteral" ->
          Some (Tree_context.base_indent_for cx node + Context.unit context)
      | "BlockSequence" | "BlockMapping" ->
          Option.map
            (fun child -> column (Syntax_node.from child))
            (Syntax_node.first_child node)
      | "QuotedLiteral" -> None
      | "Literal" ->
          let col = column from in
          if col = line_indent from then Some col
          else if to_ > pos then None
          else continue ()
      | _ -> continue ()
  in
  before (Syntax_node.resolve ~side:Left (Tree_context.node cx) pos)

let indentation =
  let strategy =
    Node_type.match_
      [
        ("Stream", stream_indent);
        ("FlowMapping", Indent.delimited_indent ~closing:(Utf16.of_utf8 "}") ());
        ("FlowSequence", Indent.delimited_indent ~closing:(Utf16.of_utf8 "]") ());
      ]
  in
  fun node_type ->
    Option.map (Node_prop.bind Indent.indent_node_prop) (strategy node_type)

let folds =
  let fold =
    Node_type.match_
      [
        ("FlowMapping FlowSequence", fun node _ -> Fold.fold_inside node);
        ( "Item Pair BlockLiteral",
          fun node state ->
            let start =
              Text.line_bounds_at (Editor_state.doc state)
                (Syntax_node.from node)
            in
            Some { Fold.from = start.to_; to_ = Syntax_node.to_ node } );
      ]
  in
  fun node_type ->
    Option.map (Node_prop.bind Fold.fold_node_prop) (fold node_type)

let indent_on_input text =
  let length = Utf16.length text in
  let rec matches pos =
    if pos >= length then false
    else
      let ch = Utf16.get text pos in
      if Codemirror_ml_streamparser.String_stream.is_whitespace_code_unit ch
      then matches (pos + 1)
      else pos + 1 = length && (ch = 0x5d || ch = 0x7d)
  in
  matches 0

let yaml_language =
  let language_data =
    Data.empty
    |> Data.set Data.comment_tokens
         { line = Some (Utf16.of_utf8 "#"); block = None }
    |> Data.set Indent.indent_on_input_rule indent_on_input
  in
  Lezer_yaml.parser
  |> Lezer_lr.Parse.configure ~props:[ indentation; folds ]
  |> Language.Lr_language.define ~name:"yaml" ~language_data

let yaml () =
  Language.Support.create (Language.Lr_language.language yaml_language)

type frontmatter_content =
  | Language of Language.t
  | Support of Language.Support.t

let frontmatter_language =
  lazy
    (let parser : unit Lezer_lr.Parse.t =
       match Lezer_lr.Parse.deserialize (Parser_data.spec ()) with
       | Ok parser -> parser
       | Error message -> invalid_arg ("YAML frontmatter: " ^ message)
     in
     let highlighting =
       match Highlight.style_tags [ ("DashLine", [ Highlight.Tags.meta ]) ] with
       | Ok source -> source
       | Error _ -> invalid_arg "YAML frontmatter: invalid highlight selector"
     in
     parser
     |> Lezer_lr.Parse.configure ~props:[ highlighting ]
     |> Language.Lr_language.define ~name:"yaml-frontmatter")

let yaml_frontmatter ~content =
  let language, support =
    match content with
    | Language language -> (language, None)
    | Support support ->
        ( Language.Support.language support,
          Some (Language.Support.support support) )
  in
  let yaml_parser =
    Language.parser (Language.Lr_language.language yaml_language)
  in
  let body_parser = Language.parser language in
  let yaml_mount =
    Some { Mix.parser = yaml_parser; overlay = None; bracketed = false }
  in
  let body_mount =
    Some { Mix.parser = body_parser; overlay = None; bracketed = false }
  in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        match Syntax_node.name node with
        | "FrontmatterContent" -> yaml_mount
        | "Body" -> body_mount
        | _ -> None)
  in
  Lazy.force frontmatter_language
  |> Language.Lr_language.configure ~wrap
  |> Language.Lr_language.language
  |> Language.Support.create ?support
