(* Adapted from @codemirror/lang-go 6.0.1, src/go.ts, at
   b6aa0b765989c9bc0924def77fdef2f25be5ca70. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module State = Codemirror_ml_state
module Completion = Codemirror_ml_autocomplete.Completion
module Data = Language.Data
module Text = Indent.Text
module Tree_indent = Indent.Tree_indent_context

let is_js_whitespace = function
  | 0x09 | 0x0A | 0x0B | 0x0C | 0x0D | 0x20 | 0xA0 | 0x1680
  | 0x2028 | 0x2029 | 0x202F | 0x205F | 0x3000 | 0xFEFF -> true
  | unit -> 0x2000 <= unit && unit <= 0x200A

let skip_whitespace text =
  let length = Text.length text in
  let rec skip offset =
    if offset < length && is_js_whitespace (Text.get text offset)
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

let switch_indent context =
  let text = Tree_indent.text_after context in
  let offset = skip_whitespace text in
  let align =
    starts_with text offset "}" || keyword text offset "case"
    || keyword text offset "default"
  in
  let base = Tree_indent.base_indent context in
  Some (if align then base else base + Indent.Indent_context.unit (Tree_indent.context context))

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ("IfStatement", Indent.continued_indent ~except:if_continuation_exception ());
         ("LabeledStatement", Indent.flat_indent);
         ("SwitchBlock SelectBlock", switch_indent);
         ("Block", Indent.delimited_indent ~closing:(Input.Text.of_utf8 "}") ());
         ("BlockComment", fun _ -> None);
         ("Statement", Indent.continued_indent ~except:(fun text -> starts_with text 0 "{") ());
       ])

let folds =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "Block SwitchBlock SelectBlock LiteralValue InterfaceType StructType SpecList",
           fun node _ -> Fold.fold_inside node );
         ( "BlockComment",
           fun node _ ->
             Some { Fold.from = Syntax_node.from node + 2; to_ = Syntax_node.to_ node - 2 } );
       ])

let indent_on_input text =
  let offset = skip_whitespace text in
  let matches suffix =
    String.length suffix = Text.length text - offset
    && starts_with text offset suffix
  in
  matches "case" || matches "default" || matches "}"

let go_language =
  let utf16 = State.Utf16.of_utf8 in
  let language_data =
    Data.empty
    |> Data.set Data.close_brackets
         { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\""; "`" ]); before = None; string_prefixes = None }
    |> Data.set Data.comment_tokens
         { line = Some (utf16 "//"); block = Some { opening = utf16 "/*"; closing = utf16 "*/" } }
    |> Data.set Indent.indent_on_input_rule indent_on_input
  in
  Lezer_go.parser
  |> Lezer_lr.Parse.configure ~props:[ indentation; folds ]
  |> Language.Lr_language.define ~name:"go" ~language_data

let keywords =
  let units word = State.Utf16.of_utf8 word |> State.Utf16.to_code_units in
  let kind = units "keyword" in
  String.split_on_char ' '
    "interface struct chan map package go return break continue goto fallthrough else defer range true false nil"
  |> List.map (fun word -> Completion.make ~kind (units word))

let list_source : Completion.producer =
  let slice state ~from ~to_ =
    State.Editor_state.slice_doc state ~from ~to_ () |> State.Utf16.to_code_units
  and line_start state pos =
    (State.Text.line_bounds_at (State.Editor_state.doc state) pos).from
  in
  let complete = Completion.complete_from_list ~slice ~line_start (Snippets.snippets @ keywords) in
  fun (context : Completion.editor_context) ->
    let rec allowed node =
      not (Complete.suppressed node)
      && (Node_type.is_top (Syntax_node.node_type node)
         || match Syntax_node.parent node with None -> true | Some parent -> allowed parent)
    in
    if allowed (Complete.resolved_node context.state context.pos) then complete context
    else Completion.Immediate None

let candidates_source = Completion.source list_source
let local_source =
  Completion.source Complete.local_completion_source

let go () =
  let language = Language.Lr_language.language go_language in
  let source source =
    State.Facet.of_ (Language.data language)
      (Data.set Completion.language_data source Data.empty)
  in
  let support = State.Extension.group [ source candidates_source; source local_source ] in
  Language.Support.create ~support language
