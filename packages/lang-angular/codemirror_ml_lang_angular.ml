(* Adapted from @codemirror/lang-angular src/angular.ts at
   55bf1cdebf806484d223c694f8b84584a54d5794.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT, see LICENSE). *)

open Lezer_common
open Codemirror_ml_language

module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Html = Codemirror_ml_lang_html
module Javascript = Codemirror_ml_lang_javascript
module Parse = Lezer_lr.Parse
module State = Codemirror_ml_state
module Text = Input.Text

let highlighting =
  let open Highlight in
  match
    style_tags
      [
        ("Text", [ Tags.content ]);
        ("Is", [ Tags.definition_operator ]);
        ("AttributeName", [ Tags.attribute_name ]);
        ( "AttributeValue ExpressionAttributeValue StatementAttributeValue",
          [ Tags.attribute_value ] );
        ("Entity", [ Tags.character ]);
        ("InvalidEntity", [ Tags.invalid ]);
        ("BoundAttributeName/Identifier", [ Tags.attribute_name ]);
        ("EventName/Identifier", [ Tags.special Tags.attribute_name ]);
        ("ReferenceName/Identifier", [ Tags.variable_name ]);
        ("DirectiveName/Identifier", [ Tags.keyword ]);
        ("{{ }}", [ Tags.brace ]);
        ("( )", [ Tags.paren ]);
        ("[ ]", [ Tags.bracket ]);
        (* The pinned selector styles "#" only. *)
        ("# '*'", [ Tags.punctuation ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Angular highlight selector"

let content_parser =
  match
    Parse.deserialize
      (Parser_data.spec ~text:Tokens.text ~attr_single:Tokens.attr_single
         ~attr_double:Tokens.attr_double ~script_attr_single:Tokens.script_attr_single
         ~script_attr_double:Tokens.script_attr_double ())
  with
  | Ok parser -> Parse.configure ~props:[ highlighting ] parser
  | Error message -> failwith ("Invalid Angular parser tables: " ^ message)

let attribute_parser = Parse.configure ~top:"Attribute" content_parser

let direct_mount parser = Some { Mix.parser; overlay = None; bracketed = false }

let statement_mount =
  direct_mount
    (Parse.as_parser (Language.Lr_language.parser Javascript.javascript_language))

let expression_mount =
  Javascript.javascript_language
  |> Language.Lr_language.configure ~top:"SingleExpression"
  |> Language.Lr_language.parser
  |> Parse.as_parser
  |> direct_mount

let content_mount =
  let wrap =
    Mix.parse_mixed (fun node _ ->
        if Syntax_node.name node = "InterpolationContent" then expression_mount
        else None)
  in
  direct_mount (Parse.as_parser (Parse.configure ~wrap content_parser))

let attribute_mount =
  let wrap =
    Mix.parse_mixed (fun node _ ->
        match Syntax_node.name node with
        | "InterpolationContent" -> expression_mount
        | "AttributeInterpolation" ->
            (* Event handlers and directives accept JavaScript statements. *)
            if
              Option.exists
                (fun parent -> Syntax_node.name parent = "StatementAttributeValue")
                (Syntax_node.parent node)
            then statement_mount
            else expression_mount
        | _ -> None)
  in
  direct_mount (Parse.as_parser (Parse.configure ~wrap attribute_parser))

let angular_attribute node input =
  (* Match /^[*#(\[]|\{\{/ over the attribute's source. *)
  let from = Syntax_node.from node and to_ = Syntax_node.to_ node in
  let source = Input.read input ~from ~to_ in
  let length = Text.length source in
  let rec has_interpolation offset =
    offset + 1 < length
    && (Text.get source offset = 123 && Text.get source (offset + 1) = 123
        || has_interpolation (offset + 1))
  in
  length > 0
  && match Text.get source 0 with
     | 42 | 35 | 40 | 91 -> true
     | _ -> has_interpolation 0

let base_html = Html.configure_html ~self_closing_tags:true ()

let make_angular base =
  let wrap =
    Mix.parse_mixed (fun node input ->
        match Syntax_node.name node with
        | "Attribute" when angular_attribute node input -> attribute_mount
        | "Text" -> content_mount
        | _ -> None)
  in
  Language.Lr_language.configure ~name:"angular" ~wrap
    (Html.configured_lr_language base)

let angular_language = make_angular base_html

let indent_on_input text =
  (* Match ECMAScript /^\s*[\}\]]$/. *)
  let length = Text.length text in
  let rec matches offset =
    if offset = length - 1 then
      match Text.get text offset with 93 | 125 -> true | _ -> false
    else
      Codemirror_ml_streamparser.String_stream.is_whitespace_code_unit
        (Text.get text offset)
      && matches (offset + 1)
  in
  length > 0 && matches 0

let angular_data =
  Language.Data.empty
  |> Language.Data.set Language.Data.close_brackets
       { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "["; "{"; "\"" ]);
         before = None; string_prefixes = None }
  |> Language.Data.set Indent.indent_on_input_rule indent_on_input

let angular ?base () =
  let base, language =
    match base with
    | None -> (base_html, angular_language)
    | Some base -> (base, make_angular base)
  in
  let language = Language.Lr_language.language language in
  let support =
    State.Extension.group
      [
        Language.Support.support (Html.configured_support base);
        State.Facet.of_ (Language.data language) angular_data;
      ]
  in
  Language.Support.create ~support language
