(* Adapted from @codemirror/lang-cpp 6.0.3, src/cpp.ts, at
   6abf50cbc667c1fcebbf37d6d70c8e159eb41090. See LICENSE. *)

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
  (* The upstream word boundary also applies to the opening brace. *)
  (starts_with text offset "{" && is_word text (offset + 1))
  || keyword text offset "catch"

let case_indent context =
  Some
    (Tree_indent.base_indent context
    + Indent.Indent_context.unit (Tree_indent.context context))

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ( "IfStatement",
           Indent.continued_indent ~except:if_continuation_exception () );
         ( "TryStatement",
           Indent.continued_indent ~except:try_continuation_exception () );
         ("LabeledStatement", Indent.flat_indent);
         ("CaseStatement", case_indent);
         ("BlockComment", fun _ -> None);
         ( "CompoundStatement",
           Indent.delimited_indent ~closing:(Input.Text.of_utf8 "}") () );
         ( "Statement",
           Indent.continued_indent
             ~except:(fun text -> starts_with text 0 "{")
             () );
       ])

let folds =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "DeclarationList CompoundStatement EnumeratorList \
            FieldDeclarationList InitializerList",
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

let cpp_language =
  let utf16 = Codemirror_ml_state.Utf16.of_utf8 in
  let language_data =
    Data.empty
    |> Data.set Data.comment_tokens
         {
           line = Some (utf16 "//");
           block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
         }
    |> Data.set Indent.indent_on_input_rule indent_on_input
    |> Data.set Data.close_brackets
         {
           brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]);
           before = None;
           string_prefixes =
             Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "L"; "u"; "U"; "u8"; "LR"; "UR"; "uR"; "u8R"; "R" ]);
         }
  in
  Lezer_cpp.parser
  |> Lezer_lr.Parse.configure ~props:[ indentation; folds ]
  |> Language.Lr_language.define ~name:"cpp" ~language_data

let cpp () =
  Language.Support.create (Language.Lr_language.language cpp_language)
