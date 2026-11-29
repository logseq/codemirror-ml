(* Adapted from @codemirror/lang-php 6.0.2, src/php.ts, at
   ce25655e29f32714d3f9b7b3732084445821907d.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_language
open Lezer_common
module Data = Language.Data
module Text = Input.Text
module Tree_indent = Indent.Tree_indent_context

let is_space = function
  | 0x0020 | 0x00a0 | 0x1680 | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000
  | 0xfeff ->
      true
  | code ->
      (code >= 0x0009 && code <= 0x000d) || (code >= 0x2000 && code <= 0x200a)

let skip_whitespace text =
  let length = Text.length text in
  let rec skip offset =
    if offset < length && is_space (Text.get text offset) then skip (offset + 1)
    else offset
  in
  skip 0

let starts_with text offset prefix =
  let length = String.length prefix in
  let rec matches index =
    index = length
    || Text.get text (offset + index) = Char.code prefix.[index]
       && matches (index + 1)
  in
  length <= Text.length text - offset && matches 0

let is_word text offset =
  if offset >= Text.length text then false
  else
    let code = Text.get text offset in
    (code >= 48 && code <= 57)
    || (code >= 65 && code <= 90)
    || code = 95
    || (code >= 97 && code <= 122)

let keyword text offset word =
  starts_with text offset word
  && not (is_word text (offset + String.length word))

let continuation_exception ~skip_space names text =
  let start = if skip_space then skip_whitespace text else 0 in
  starts_with text start "{" || List.exists (keyword text start) names

let indent_units context units =
  Some
    (Tree_indent.base_indent context
    + (units * Indent.Indent_context.unit (Tree_indent.context context)))

let switch_indent context =
  let text = Tree_indent.text_after context in
  let start = skip_whitespace text in
  let units =
    if starts_with text start "}" then 0
    else if keyword text start "case" || keyword text start "default" then 1
    else 2
  in
  indent_units context units

let indentation =
  let continued ~skip_space names =
    Indent.continued_indent
      ~except:(continuation_exception ~skip_space names)
      ()
  in
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ( "IfStatement",
           continued ~skip_space:true [ "else"; "elseif"; "endif" ] );
         ("TryStatement", continued ~skip_space:true [ "catch"; "finally" ]);
         ("SwitchBody", switch_indent);
         ("ColonBlock ArrowFunction", fun context -> indent_units context 1);
         ( "Block EnumBody DeclarationList",
           Indent.delimited_indent ~closing:(Text.of_utf8 "}") () );
         ("String BlockComment", fun _ -> None);
         ( "Statement",
           continued ~skip_space:false
             [ "endfor"; "endforeach"; "endswitch"; "endwhile" ] );
       ])

let folds =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "Block EnumBody DeclarationList SwitchBody ArrayExpression ValueList",
           fun node _ -> Fold.fold_inside node );
         ( "ColonBlock",
           fun node _ ->
             Some
               {
                 Fold.from = Syntax_node.from node + 1;
                 to_ = Syntax_node.to_ node;
               } );
         ( "BlockComment",
           fun node _ ->
             Some
               {
                 Fold.from = Syntax_node.from node + 2;
                 to_ = Syntax_node.to_ node - 2;
               } );
       ])

let indent_triggers =
  [
    "case ";
    "default:";
    "endif";
    "endfor";
    "endforeach";
    "endswitch";
    "endwhile";
    "else";
    "elseif";
    "{";
    "}";
  ]

let indent_on_input text =
  let start = skip_whitespace text in
  let remaining = Text.length text - start in
  List.exists
    (fun trigger ->
      String.length trigger = remaining && starts_with text start trigger)
    indent_triggers

let php_language =
  let utf16 = Text.of_utf8 in
  let language_data =
    Data.empty
    |> Data.set Data.comment_tokens
         {
           line = Some (utf16 "//");
           block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
         }
    |> Data.set Indent.indent_on_input_rule indent_on_input
    |> Data.set Data.word_chars (utf16 "$")
    |> Data.set Data.close_brackets
         {
           brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]);
           before = None;
           string_prefixes = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "b"; "B" ]);
         }
  in
  Lezer_php.parser
  |> Lezer_lr.Parse.configure ~props:[ indentation; folds ]
  |> Language.Lr_language.define ~name:"php" ~language_data

let wrap_base_language language =
  let parser = Language.parser language in
  let overlay node =
    if Syntax_node.name node = "Text" then Mix.Include else Mix.Skip
  in
  Mix.parse_mixed (fun node _ ->
      if Node_type.is_top (Syntax_node.node_type node) then
        Some
          { parser; overlay = Some (Mix.Predicate overlay); bracketed = false }
      else None)

let php ?(plain = false) ?base_language () =
  let base_language, support =
    match base_language with
    | Some base_language -> (base_language, None)
    | None ->
        let html = Codemirror_ml_lang_html.html ~match_closing_tags:false () in
        ( Some (Language.Support.language html),
          Some (Language.Support.support html) )
  in
  let top = if plain then "Program" else "Template" in
  let wrap = Option.map wrap_base_language base_language in
  php_language
  |> Language.Lr_language.configure ~top ?wrap
  |> Language.Lr_language.language
  |> Language.Support.create ?support

let php_with_base ?plain ~base_language () = php ?plain ~base_language ()
