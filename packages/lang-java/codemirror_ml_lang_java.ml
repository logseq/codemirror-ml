(* Adapted from @codemirror/lang-java 6.0.2, src/java.ts, at
   a75c10204fccf9b42d1172208a5eb7799a54c11e.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_language
open Lezer_common
module Data = Language.Data
module Text = Indent.Text
module Tree_indent = Indent.Tree_indent_context

let skip_whitespace text =
  let length = Text.length text in
  let rec skip offset =
    if
      offset < length
      && Codemirror_ml_streamparser.String_stream.is_whitespace_code_unit
           (Text.get text offset)
    then skip (offset + 1)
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
    (0x30 <= code && code <= 0x39)
    || (0x41 <= code && code <= 0x5A)
    || code = 0x5F
    || (0x61 <= code && code <= 0x7A)

let keyword text offset word =
  starts_with text offset word
  && not (is_word text (offset + String.length word))

let if_continuation_exception text =
  let offset = skip_whitespace text in
  starts_with text offset "{" || keyword text offset "else"

let try_continuation_exception text =
  let offset = skip_whitespace text in
  (* The upstream word boundary applies to all three alternatives, including
     the opening brace. A boundary after a brace needs a following word unit. *)
  (starts_with text offset "{" && is_word text (offset + 1))
  || keyword text offset "catch"
  || keyword text offset "finally"

let switch_indent context =
  let text = Tree_indent.text_after context in
  let offset = skip_whitespace text in
  let units =
    if starts_with text offset "}" then 0
    else if keyword text offset "case" || keyword text offset "default" then 1
    else 2
  in
  Some
    (Tree_indent.base_indent context
    + (units * Indent.Indent_context.unit (Tree_indent.context context)))

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ( "IfStatement",
           Indent.continued_indent ~except:if_continuation_exception () );
         ( "TryStatement",
           Indent.continued_indent ~except:try_continuation_exception () );
         ("LabeledStatement", Indent.flat_indent);
         ("SwitchBlock", switch_indent);
         ("Block", Indent.delimited_indent ~closing:(Input.Text.of_utf8 "}") ());
         ("BlockComment", fun _ -> None);
         ( "Statement",
           Indent.continued_indent
             ~except:(fun text -> starts_with text 0 "{")
             () );
       ])

let folds =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "Block SwitchBlock ClassBody ElementValueArrayInitializer \
            ModuleBody EnumBody ConstructorBody InterfaceBody ArrayInitializer",
           fun node _ -> Fold.fold_inside node );
         ( "BlockComment",
           fun node _ ->
             Some
               {
                 Fold.from = Syntax_node.from node + 2;
                 to_ = Syntax_node.to_ node - 2;
               } );
       ])

let indent_on_input text =
  let offset = skip_whitespace text in
  let matches suffix =
    String.length suffix = Text.length text - offset
    && starts_with text offset suffix
  in
  matches "case " || matches "default:" || matches "{" || matches "}"

let java_language =
  let utf16 = Codemirror_ml_state.Utf16.of_utf8 in
  let language_data =
    Data.empty
    |> Data.set Data.comment_tokens
         {
           line = Some (utf16 "//");
           block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
         }
    |> Data.set Indent.indent_on_input_rule indent_on_input
  in
  Lezer_java.parser
  |> Lezer_lr.Parse.configure ~props:[ indentation; folds ]
  |> Language.Lr_language.define ~name:"java" ~language_data

let java () =
  Language.Support.create (Language.Lr_language.language java_language)
