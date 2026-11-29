(* Adapted from @codemirror/lang-jinja 6.0.1, src/jinja.ts,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c.
   Copyright (C) 2025 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module State = Codemirror_ml_state
module Completion = Codemirror_ml_autocomplete.Completion
module Autocomplete = Codemirror_ml_autocomplete.Editor
module Closebrackets = Codemirror_ml_autocomplete.Closebrackets
module View = Codemirror_ml_view
module Utf16 = State.Utf16
module Highlight = Codemirror_ml_lezer_highlight.Highlight

type ('view, 'node) completion_config = ('view, 'node) Complete.config = {
  tags : ('view, 'node) Completion.t list;
  variables : ('view, 'node) Completion.t list;
  properties :
    (Utf16.t list ->
    State.Editor_state.t ->
    (State.Editor_state.t, 'view) Completion.context ->
    ('view, 'node) Completion.t list)
    option;
}

let default_completion_config = Complete.default_config
let jinja_completion_source = Complete.source

type completion_config_provider = {
  config : 'view 'node. ('view, 'node) Autocomplete.host -> ('view, 'node) completion_config;
}

let default_provider = { config = (fun _ -> default_completion_config) }

let is_whitespace = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff -> true
  | n -> n >= 0x2000 && n <= 0x200a

let skip_space text pos =
  let length = Utf16.length text in
  let rec skip pos =
    if pos < length && is_whitespace (Utf16.get text pos) then
      skip (pos + 1)
    else pos
  in
  skip pos

let is_char text pos ch =
  pos < Utf16.length text && Utf16.get text pos = Char.code ch

let starts_with text pos word =
  let length = String.length word in
  let rec loop i = i = length || (is_char text (pos + i) word.[i] && loop (i + 1)) in
  loop 0

let after_tag_open text pos =
  if starts_with text pos "{%" then
    let after = pos + 2 in
    Some (skip_space text (if is_char text after '-' then after + 1 else after))
  else None

let after_optional_tag_open text =
  let pos = skip_space text 0 in
  Option.value (after_tag_open text pos) ~default:pos

let is_word_at text pos =
  if pos >= Utf16.length text then false
  else
    let n = Utf16.get text pos in
    (n >= 65 && n <= 90) || (n >= 97 && n <= 122) || (n >= 48 && n <= 57) || n = 95

let branch_indent text =
  let start = after_optional_tag_open text in
  List.exists
    (fun word ->
      starts_with text start word
      && not (is_word_at text (start + String.length word)))
    [ "endif"; "endfor"; "else"; "elif" ]

let end_indent text =
  let start = after_optional_tag_open text in
  starts_with text start "end" && is_word_at text (start + 3)

let indent_on_input text =
  match after_tag_open text (skip_space text 0) with
  | None -> false
  | Some start ->
      List.exists
        (fun word ->
          start + String.length word = Utf16.length text
          && starts_with text start word)
        [ "end"; "elif"; "else" ]

let statement_indent except context =
  let open Indent in
  let state_context = Tree_indent_context.context context in
  let line_indent =
    Indent_context.line_indent state_context
      (Syntax_node.from (Tree_indent_context.node context))
  in
  Some
    (line_indent
    + if except (Tree_indent_context.text_after context) then 0
      else Indent_context.unit state_context)

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ("Tag", Indent.delimited_indent ~closing:(Utf16.of_utf8 "%}") ());
         ("IfStatement ForStatement", statement_indent branch_indent);
         ("Statement", statement_indent end_indent);
       ])

let folding =
  let fold node _ =
    match (Syntax_node.first_child node, Syntax_node.last_child node) with
    | Some first, Some last
      when Syntax_node.name first = "Tag" || Syntax_node.name first = "{#" ->
        let to_ =
          match Syntax_node.name last with
          | "EndTag" | "#}" -> Syntax_node.from last
          | _ -> Syntax_node.to_ node
        in
        Some { Range.from = Syntax_node.to_ first; to_ }
    | _ -> None
  in
  Node_prop.add Fold.fold_node_prop (Node_type.match_ [ ("Statement Comment", fold) ])

let highlighting =
  let open Highlight in
  let open Tags in
  match
    style_tags
      [
        ("TagName raw endraw filter endfilter as trans pluralize endtrans with endwith autoescape endautoescape", [ keyword ]);
        ("required scoped recursive with without context ignore missing", [ modifier ]);
        ("self", [ self ]);
        ("loop super", [ standard variable_name ]);
        ("if elif else endif for endfor call endcall", [ control_keyword ]);
        ("block endblock set endset macro endmacro import from include", [ definition_keyword ]);
        ("Comment/...", [ block_comment ]);
        ("VariableName", [ variable_name ]);
        ("Definition", [ definition variable_name ]);
        ("PropertyName", [ property_name ]);
        ("FilterName", [ special variable_name ]);
        ("ArithOp", [ arithmetic_operator ]);
        ("AssignOp", [ definition_operator ]);
        ("not and or", [ logic_operator ]);
        ("CompareOp", [ compare_operator ]);
        ("in is", [ operator_keyword ]);
        ("FilterOp ConcatOp", [ operator ]);
        ("StringLiteral", [ string ]);
        ("NumberLiteral", [ number ]);
        ("BooleanLiteral", [ bool ]);
        ("{% %} {# #} {{ }} { }", [ brace ]);
        ("( )", [ paren ]);
        (".", [ deref_operator ]);
        (": , .", [ punctuation ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Jinja highlight selector"

let tag_language =
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~base:Tokens.base ~raw:Tokens.raw ()) with
  | Error message -> failwith ("Invalid Jinja parser tables: " ^ message)
  | Ok parser ->
      let data = Language.Data.set Indent.indent_on_input_rule indent_on_input Language.Data.empty in
      parser
      |> Lezer_lr.Parse.configure ~props:[ highlighting; indentation; folding ]
      |> Language.Lr_language.define ~name:"jinja" ~language_data:data

let make_jinja base =
  let parser = Language.parser base in
  let overlay node =
    match Syntax_node.name node with
    | "Text" | "RawText" -> Mix.Include
    | _ -> Mix.Skip
  in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        if Node_type.is_top (Syntax_node.node_type node) then
          Some { Mix.parser; overlay = Some (Mix.Predicate overlay); bracketed = false }
        else None)
  in
  Language.Lr_language.configure ~name:"jinja" ~wrap tag_language

let close_percent_brace state ~from ~to_ text =
  let open State in
  if
    from = to_ && from > 0 && from < Text.length (Editor_state.doc state)
    && Utf16.length text = 1 && is_char text 0 '%'
    && Utf16.equal (Editor_state.slice_doc state ~from:(from - 1) ~to_:(to_ + 1) ())
         (Utf16.of_utf8 "{}")
  then
    let insert = Change_set.String (Utf16.of_utf8 "%%") in
    let change =
      Editor_state.change_by_range state (fun range ->
          let from = Selection_range.from range and to_ = Selection_range.to_ range in
          {
            Editor_state.range = Selection_range.cursor (from + 1);
            changes = Some (Change_set.Edit { from; to_ = Some to_; insert = Some insert });
            effects = [];
          })
    in
    Some
      (Editor_state.update state
         [ change; Transaction.spec ~scroll_into_view:true ~user_event:"input.type" () ])
  else None

let handle_percent_brace view (edit : View.Domchange.edit) ~default:_ =
  if State.Text.length edit.inserted <> 1 then false
  else
    let state = View.Editor_view.state view in
    let { View.Domchange.from_; to_ } = edit.replaced in
    match close_percent_brace state ~from:from_ ~to_ (State.Text.to_string edit.inserted) with
    | None -> false
    | Some transaction -> Result.is_ok (View.Editor_view.dispatch view transaction)

let default_base = Codemirror_ml_lang_html.html ()
let default_base_language = Language.Support.language default_base
let jinja_language = make_jinja default_base_language

let jinja ?(config = default_provider) ?(base = default_base) () =
  let open Language in
  let base_language = Support.language base in
  let lr_language =
    if base_language == default_base_language then jinja_language else make_jinja base_language
  in
  let lang = Lr_language.language lr_language in
  let base_data =
    Data.set Closebrackets.language_data
      { brackets = Some [ Utf16.of_utf8 "{" ]; before = None; string_prefixes = None }
      Data.empty
  in
  let source =
    { Autocomplete.run = (fun host -> jinja_completion_source ~config:(config.config host) ()) }
  in
  let jinja_data = Data.set Codemirror_ml_autocomplete.Completion.language_data (Autocomplete.bind source) Data.empty in
  Support.create lang
    ~support:
      (State.Extension.group
         [
           Support.support base;
           State.Facet.of_ (data lang) jinja_data;
           State.Facet.of_ (data base_language) base_data;
           State.Facet.of_ View.Editor_view.input_handler handle_percent_brace;
         ])

let jinja_with_base ?config ~base () = jinja ?config ~base ()
