(* Adapted from @codemirror/lang-liquid 6.3.4 src/liquid.ts at
   2afa0e21101505fdf5f433c14c5f757f90115179 (MIT, see LICENSE). *)

open Codemirror_ml_language
open Lezer_common

module Utf16 = Codemirror_ml_state.Utf16
module Extension = Codemirror_ml_state.Extension
module Facet = Codemirror_ml_state.Facet
module Complete = Complete
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Completion_editor = Codemirror_ml_autocomplete.Editor
module Domchange = Codemirror_ml_view.Domchange
module Editor_view = Codemirror_ml_view.Editor_view

let highlighting =
  let open Highlight in
  let open Tags in
  match
    style_tags
      [
        ( "cycle comment endcomment raw endraw echo increment decrement liquid in with as",
          [ keyword ] );
        ("empty forloop tablerowloop", [ atom ]);
        ( "if elsif else endif unless endunless case endcase for endfor tablerow endtablerow break continue",
          [ control_keyword ] );
        ("assign capture endcapture", [ definition_keyword ]);
        ("contains", [ operator_keyword ]);
        ("render include", [ module_keyword ]);
        ("VariableName", [ variable_name ]);
        ("TagName", [ keyword ]);
        ("FilterName", [ function_ variable_name ]);
        ("PropertyName", [ property_name ]);
        ("ParameterName", [ attribute_name ]);
        ("CompareOp", [ compare_operator ]);
        ("AssignOp", [ definition_operator ]);
        ("LogicOp", [ logic_operator ]);
        ("NumberLiteral", [ number ]);
        ("StringLiteral", [ string ]);
        ("BooleanLiteral", [ bool ]);
        ("InlineComment", [ line_comment ]);
        ("CommentText", [ block_comment ]);
        ("{% %} {{ }}", [ brace ]);
        ("[ ]", [ bracket ]);
        ("( )", [ paren ]);
        (".", [ deref_operator ]);
        (", .. : |", [ punctuation ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Liquid highlight selector"

let ascii_word code =
  (code >= 48 && code <= 57) || (code >= 65 && code <= 90)
  || (code >= 97 && code <= 122) || code = 95

let code_at text pos =
  if pos < Utf16.length text then Utf16.get text pos else -1

let skip_space text =
  let rec loop pos =
    if Codemirror_ml_streamparser.String_stream.is_whitespace_code_unit
         (code_at text pos)
    then loop (pos + 1)
    else pos
  in
  loop

let starts_with text ~pos word =
  let length = String.length word in
  let rec loop index =
    index = length
    || (code_at text (pos + index) = Char.code word.[index] && loop (index + 1))
  in
  loop 0

let after_tag_start text pos =
  if starts_with text ~pos "{%" then
    let after = pos + 2 in
    let after = if code_at text after = Char.code '-' then after + 1 else after in
    Some (skip_space text after)
  else None

let indent_on_input text =
  match after_tag_start text (skip_space text 0) with
  | None -> false
  | Some pos ->
      List.exists
        (fun word ->
          pos + String.length word = Utf16.length text
          && starts_with text ~pos word)
        [ "end"; "elsif"; "else"; "when"; "" ]

let directive_indent aligns context =
  let open Indent in
  let indent_context = Tree_indent_context.context context in
  let node = Tree_indent_context.node context in
  let text = Tree_indent_context.text_after context in
  let start = skip_space text 0 in
  let pos = Option.value ~default:start (after_tag_start text start) in
  let base = Indent_context.line_indent indent_context (Syntax_node.from node) in
  Some (if aligns text pos then base else base + Indent_context.unit indent_context)

let aligns_end text pos =
  starts_with text ~pos "end" && ascii_word (code_at text (pos + 3))

let aligns_keyword words text pos =
  List.exists
    (fun word ->
      starts_with text ~pos word
      && not (ascii_word (code_at text (pos + String.length word))))
    words

let indentation =
  let open Indent in
  Node_prop.add indent_node_prop
    (Node_type.match_
       [
         ("Tag", delimited_indent ~closing:(Utf16.of_utf8 "%}") ());
         ( "UnlessDirective ForDirective TablerowDirective CaptureDirective",
           directive_indent aligns_end );
         ("IfDirective", directive_indent (aligns_keyword [ "endif"; "else"; "elsif" ]));
         ("CaseDirective", directive_indent (aligns_keyword [ "endcase"; "when" ]));
       ])

let fold_directive node _ =
  match (Syntax_node.first_child node, Syntax_node.last_child node) with
  | Some first, Some last when Syntax_node.name first = "Tag" ->
      Some
        {
          Range.from = Syntax_node.to_ first;
          to_ =
            (if Syntax_node.name last = "EndTag" then Syntax_node.from last
             else Syntax_node.to_ node);
        }
  | _ -> None

let folding =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "UnlessDirective ForDirective TablerowDirective CaptureDirective IfDirective CaseDirective RawDirective Comment",
           fold_directive );
       ])

let language_data =
  let open Language.Data in
  empty
  |> set comment_tokens { line = Some (Utf16.of_utf8 "#"); block = None }
  |> set Indent.indent_on_input_rule indent_on_input

let tag_language =
  let spec =
    Parser_data.spec ~base:Tokens.base ~raw:Tokens.raw ~comment:Tokens.comment
      ~inline_comment:Tokens.inline_comment ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Error message -> failwith ("Invalid Liquid parser tables: " ^ message)
  | Ok parser ->
      parser
      |> Lezer_lr.Parse.configure ~props:[ highlighting; indentation; folding ]
      |> Language.Lr_language.define ~name:"liquid" ~language_data

let with_base base =
  let parser = Language.parser base in
  let overlay =
    Mix.Predicate
      (fun node ->
        match Syntax_node.name node with
        | "Text" | "RawText" -> Mix.Include
        | _ -> Mix.Skip)
  in
  let nested = Some { Mix.parser; overlay = Some overlay; bracketed = false } in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        if Node_type.is_top (Syntax_node.node_type node) then nested else None)
  in
  Language.Lr_language.configure ~wrap tag_language

let default_base = Codemirror_ml_lang_html.html ()
let default_base_language = Language.Support.language default_base
let liquid_language = with_base default_base_language

type completion_options = {
  for_host :
    'view 'node.
    ('view, 'node) Completion_editor.host ->
    ('view, 'node) Complete.config;
}

let default_completion = { for_host = (fun _ -> Complete.default_config) }
let liquid_completion_source = Complete.source

let close_percent_brace =
  Facet.of_ Editor_view.input_handler
    (fun view (edit : Domchange.edit) ~default:_ ->
      match
        Complete.close_percent_brace (Editor_view.state view)
          ~from:edit.replaced.from_ ~to_:edit.replaced.to_
          (Codemirror_ml_state.Text.to_string edit.inserted)
      with
      | None -> false
      | Some tr -> Result.is_ok (Editor_view.dispatch view tr))

let liquid ?(completion = default_completion) ?(base = default_base) () =
  let base_language = Language.Support.language base in
  let lr =
    if base_language == default_base_language then liquid_language
    else with_base base_language
  in
  let liquid_language = Language.Lr_language.language lr in
  let open Language in
  let close_brackets =
    Data.set Data.close_brackets
      { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "{" ]); before = None; string_prefixes = None }
      Data.empty
    |> Facet.of_ (data base_language)
  in
  let completion_extension =
    let source =
      { Completion_editor.run = (fun host -> Complete.source ~config:(completion.for_host host) ()) }
    in
    Data.set Codemirror_ml_autocomplete.Completion.language_data (Completion_editor.bind source) Data.empty
    |> Facet.of_ (data liquid_language)
  in
  let support =
    Extension.group
      [ Support.support base; completion_extension; close_brackets; close_percent_brace ]
  in
  Support.create ~support liquid_language
