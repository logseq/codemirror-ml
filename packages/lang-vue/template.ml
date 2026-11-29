(* Adapted from @codemirror/lang-vue 0.1.3, src/vue.ts, at upstream commit
   50efb40d5a538b9397953b4eb51d94d984ab9efa.

   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others
   MIT License, see LICENSE in the repository root. *)

open Lezer_common
open Lezer_lr

let highlighting =
  let open Codemirror_ml_lezer_highlight.Highlight in
  match
    style_tags
      [
        ("Text", [ Tags.content ]);
        ("Is", [ Tags.definition_operator ]);
        ("AttributeName", [ Tags.attribute_name ]);
        ("VueAttributeName", [ Tags.keyword ]);
        ("Identifier", [ Tags.variable_name ]);
        ("AttributeValue ScriptAttributeValue", [ Tags.attribute_value ]);
        ("Entity", [ Tags.character ]);
        ("{{ }}", [ Tags.brace ]);
        ("@ :", [ Tags.punctuation ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Vue highlight selector"

let content_parser =
  match Parse.deserialize (Parser_data.spec ()) with
  | Ok parser -> Parse.configure ~props:[ highlighting ] parser
  | Error message -> failwith ("Invalid Vue parser tables: " ^ message)

let attribute_parser = Parse.configure ~top:"Attribute" content_parser

type region = Content | Attribute

let template_region node input =
  match Syntax_node.name node with
  | "Text" -> Some Content
  | "Attribute" ->
      let from = Syntax_node.from node in
      let prefix = Input.read input ~from ~to_:(from + 2) in
      let length = Input.Text.length prefix in
      if length = 0 then None
      else
        let first = Input.Text.get prefix 0 in
        if
          first = Char.code '@' || first = Char.code ':'
          || (first = Char.code 'v' && length = 2
             && Input.Text.get prefix 1 = Char.code '-')
        then Some Attribute
        else None
  | _ -> None

let expression_region region node =
  match (region, Syntax_node.name node) with
  | Content, "InterpolationContent" | Attribute, "AttributeScript" -> true
  | _ -> false
