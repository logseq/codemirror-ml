(* Adapted from @codemirror/lang-rust 6.0.2, src/rust.ts, at
   b78f62a7f3457c876f823460dc1123130a96ffa0. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module Data = Language.Data
module Text = Indent.Text

(* ECMAScript's [\s] matches WhiteSpace and LineTerminator code units. *)
let is_ecmascript_whitespace = function
  | 0x0020 | 0x00a0 | 0x1680 | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000
  | 0xfeff ->
      true
  | code -> (0x0009 <= code && code <= 0x000d) || (0x2000 <= code && code <= 0x200a)

let skip_whitespace text =
  let length = Text.length text in
  let rec skip offset =
    if offset < length && is_ecmascript_whitespace (Text.get text offset)
    then skip (offset + 1)
    else offset
  in
  skip 0

let at text offset char =
  offset < Text.length text && Text.get text offset = Char.code char

let ascii_word text offset =
  if offset >= Text.length text then false
  else
    let code = Text.get text offset in
    (code >= Char.code '0' && code <= Char.code '9')
    || (code >= Char.code 'a' && code <= Char.code 'z')
    || (code >= Char.code 'A' && code <= Char.code 'Z')
    || code = Char.code '_'

let if_continuation_exception text =
  let offset = skip_whitespace text in
  at text offset '{'
  || (at text offset 'e' && at text (offset + 1) 'l'
      && at text (offset + 2) 's' && at text (offset + 3) 'e'
      && not (ascii_word text (offset + 4)))

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ("IfExpression", Indent.continued_indent ~except:if_continuation_exception ());
         ("String BlockComment", fun _ -> None);
         ("AttributeItem", Indent.Tree_indent_context.continue);
         ("Statement MatchArm", Indent.continued_indent ());
       ])

let folds =
  Node_prop.add Fold.fold_node_prop (fun type_ ->
      let name = Node_type.name type_ in
      if String.ends_with ~suffix:"Block" name
         || String.ends_with ~suffix:"edTokens" name
         || String.ends_with ~suffix:"List" name
      then Some (fun node _ -> Fold.fold_inside node)
      else if name = "BlockComment" then
        Some (fun node _ ->
            Some { Fold.from = Syntax_node.from node + 2; to_ = Syntax_node.to_ node - 2 })
      else None)

let indent_on_input text =
  let offset = skip_whitespace text in
  offset + 1 = Text.length text && (at text offset '{' || at text offset '}')

let rust_language =
  let utf16 = Codemirror_ml_state.Utf16.of_utf8 in
  let language_data =
    Data.empty
    |> Data.set Data.comment_tokens
         { line = Some (utf16 "//"); block = Some { opening = utf16 "/*"; closing = utf16 "*/" } }
    |> Data.set Indent.indent_on_input_rule indent_on_input
    (* Rust adds prefixes to the default close-bracket configuration. *)
    |> Data.set Data.close_brackets
         { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]); before = None; string_prefixes = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "b"; "r"; "br" ]) }
  in
  Lezer_rust.parser
  |> Lezer_lr.Parse.configure ~props:[ indentation; folds ]
  |> Language.Lr_language.define ~name:"rust" ~language_data

let rust () =
  Language.Support.create (Language.Lr_language.language rust_language)
