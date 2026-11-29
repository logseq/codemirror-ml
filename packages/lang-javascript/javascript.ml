(* Adapted from @codemirror/lang-javascript 6.2.5, src/javascript.ts,
   a202a000e8d3d107d1c340db933d9f09a828308a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Lezer_common
module Autocomplete = Codemirror_ml_autocomplete.Editor
module State = Codemirror_ml_state
module Data = Language.Data
module Lr = Language.Lr_language
module Text = State.Utf16
module Context = Indent.Indent_context
module Tree_indent = Indent.Tree_indent_context

type 'context languages = {
  javascript : 'context Lr.t;
  typescript : 'context Lr.t;
  jsx : 'context Lr.t;
  tsx : 'context Lr.t;
}

let ecmascript_whitespace = function
  | 0x0020 | 0x00a0 | 0x1680 | 0x2028 | 0x2029 | 0x202f
  | 0x205f | 0x3000 | 0xfeff -> true
  | code -> (0x0009 <= code && code <= 0x000d) || (0x2000 <= code && code <= 0x200a)

let skip_whitespace text =
  let length = Text.length text in
  let rec skip pos =
    if pos < length && ecmascript_whitespace (Text.get text pos)
    then skip (pos + 1)
    else pos
  in
  skip 0

let starts_with text pos prefix =
  let length = String.length prefix in
  let rec matches index =
    index = length
    || (Text.get text (pos + index) = Char.code prefix.[index] && matches (index + 1))
  in
  length <= Text.length text - pos && matches 0

let ascii_word code =
  (0x30 <= code && code <= 0x39)
  || (0x41 <= code && code <= 0x5a)
  || (0x61 <= code && code <= 0x7a)
  || code = 0x5f

let has_keyword text pos word =
  starts_with text pos word
  &&
  let next = pos + String.length word in
  next = Text.length text || not (ascii_word (Text.get text next))

let continuation_exception words text =
  let pos = skip_whitespace text in
  starts_with text pos "{" || List.exists (has_keyword text pos) words

let base_plus context units =
  Tree_indent.base_indent context + (units * Context.unit (Tree_indent.context context))

let switch_indent context =
  let text = Tree_indent.text_after context in
  let pos = skip_whitespace text in
  let units =
    if starts_with text pos "}" then 0
    else if has_keyword text pos "case" || has_keyword text pos "default" then 1
    else 2
  in
  Some (base_plus context units)

let jsx_indent is_closed context =
  let ctx = Tree_indent.context context in
  let base = Context.line_indent ctx (Syntax_node.from (Tree_indent.node context)) in
  Some (base + if is_closed (Tree_indent.text_after context) then 0 else Context.unit ctx)

let jsx_element_closed text = starts_with text (skip_whitespace text) "</"

let jsx_escape_closed text =
  (* The closing-brace pattern for JSXEscape is unanchored upstream. *)
  let rec find pos =
    pos < Text.length text && (Text.get text pos = Char.code '}' || find (pos + 1))
  in
  find 0

let jsx_tag_indent context =
  let ctx = Tree_indent.context context in
  Some (Context.column ctx (Syntax_node.from (Tree_indent.node context)) + Context.unit ctx)

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ("IfStatement", Indent.continued_indent ~except:(continuation_exception [ "else" ]) ());
         ("TryStatement", Indent.continued_indent ~except:(continuation_exception [ "catch"; "finally" ]) ());
         ("LabeledStatement", Indent.flat_indent);
         ("SwitchBody", switch_indent);
         ("Block", Indent.delimited_indent ~closing:(Text.of_utf8 "}") ());
         ("ArrowFunction", fun context -> Some (base_plus context 1));
         ("TemplateString BlockComment", fun _ -> None);
         ("Statement Property", Indent.continued_indent ~except:(continuation_exception []) ());
         ("JSXElement", jsx_indent jsx_element_closed);
         ("JSXEscape", jsx_indent jsx_escape_closed);
         ("JSXOpenTag JSXSelfClosingTag", jsx_tag_indent);
       ])

let is_error node = Node_type.is_error (Syntax_node.node_type node)

let before_close node from =
  Option.map
    (fun close ->
      let to_ = if is_error close then Syntax_node.to_ node else Syntax_node.from close in
      { Fold.from; to_ })
    (Syntax_node.last_child node)

let fold_jsx_element node _state =
  match Syntax_node.first_child node with
  | Some opening when Syntax_node.name opening <> "JSXSelfClosingTag" ->
      before_close node (Syntax_node.to_ opening)
  | _ -> None

let fold_jsx_tag node _state =
  match Option.bind (Syntax_node.first_child node) Syntax_node.next_sibling with
  | Some name when not (is_error name) -> before_close node (Syntax_node.to_ name)
  | _ -> None

let folds =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "Block ClassBody SwitchBody EnumBody ObjectExpression ArrayExpression ObjectType",
           fun node _ -> Fold.fold_inside node );
         ( "BlockComment",
           fun node _ -> Some { Fold.from = Syntax_node.from node + 2; to_ = Syntax_node.to_ node - 2 } );
         ("JSXElement", fold_jsx_element);
         ("JSXSelfClosingTag JSXOpenTag", fold_jsx_tag);
       ])

let indent_on_input text =
  let offset = skip_whitespace text in
  let matches suffix =
    String.length suffix = Text.length text - offset && starts_with text offset suffix
  in
  matches "case " || matches "default:" || matches "{" || matches "}" || matches "</"

let language_data =
  let utf16 = State.Utf16.of_utf8 in
  Data.empty
  |> Data.set Data.close_brackets
       { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\""; "`" ]); before = None; string_prefixes = None }
  |> Data.set Data.comment_tokens
       { line = Some (utf16 "//"); block = Some { opening = utf16 "/*"; closing = utf16 "*/" } }
  |> Data.set Indent.indent_on_input_rule indent_on_input
  |> Data.set Data.word_chars (utf16 "$")

let jsx_props =
  let utf16 = State.Utf16.of_utf8 in
  let base =
    Data.empty |> Data.set Data.comment_tokens
      { line = None; block = Some { opening = utf16 "{/*"; closing = utf16 "*/}" } }
  in
  let sublanguage =
    {
      Language.kind = Language.Extend;
      test = (fun node _state -> String.starts_with ~prefix:"JSX" (Syntax_node.name node));
      facet = Language.define_language_facet ~base ();
    }
  in
  let sublanguages = [ sublanguage ] in
  [ Node_prop.add Language.sublanguage_prop
      (fun node -> if Node_type.is_top node then Some sublanguages else None) ]

let define parser =
  let javascript =
    Lr.define ~name:"javascript" ~language_data
      (Lezer_lr.Parse.configure ~props:[ indentation; folds ] parser)
  in
  let typescript = Lr.configure ~dialect:"ts" ~name:"typescript" javascript in
  let jsx = Lr.configure ~dialect:"jsx" ~props:jsx_props javascript in
  let tsx = Lr.configure ~dialect:"jsx ts" ~name:"typescript" ~props:jsx_props javascript in
  { javascript; typescript; jsx; tsx }

let js_completions = Autocomplete.bind (Snippets.completion_source ~typescript:false)
let ts_completions = Autocomplete.bind (Snippets.completion_source ~typescript:true)
let local_completions =
  Autocomplete.bind { run = (fun _host -> Complete.local_completion_source) }

let support ?(jsx = false) ?(typescript = false) languages =
  let language =
    match (jsx, typescript) with
    | false, false -> languages.javascript
    | false, true -> languages.typescript
    | true, false -> languages.jsx
    | true, true -> languages.tsx
  in
  let completions = if typescript then ts_completions else js_completions in
  let language = Lr.language language in
  let completion_data source =
    State.Facet.of_ (Language.data language) (Data.set Codemirror_ml_autocomplete.Completion.language_data source Data.empty)
  in
  Language.Support.create language
    ~support:(State.Extension.group [ completion_data completions; completion_data local_completions ])

let rec find_open_tag node =
  match Syntax_node.name node with
  | "JSXOpenTag" | "JSXSelfClosingTag" | "JSXFragmentTag" -> Some node
  | "JSXEscape" -> None
  | _ -> Option.bind (Syntax_node.parent node) find_open_tag

let element_name state tag head =
  let rec read = function
    | None -> None
    | Some node -> (
        match Syntax_node.name node with
        | "JSXIdentifier" | "JSXBuiltin" | "JSXNamespacedName" | "JSXMemberExpression" ->
            let from = Syntax_node.from node in
            let to_ = min head (Syntax_node.to_ node) in
            if to_ <= from then None
            else Some (State.Editor_state.slice_doc state ~from ~to_ ())
        | _ -> read (Syntax_node.next_sibling node))
  in
  read (Syntax_node.first_child tag)

let close_tag_prefix = Text.of_utf8 "</"
let tag_end = Text.of_utf8 ">"

let closing_tag state ~head ~greater_than around =
  let open Option in
  let ( let* ) = bind in
  let* around =
    if Syntax_node.name around = "JSXStartTag" then Syntax_node.parent around
    else Some around
  in
  let name = Syntax_node.name around in
  if name = "JSXAttributeValue" && Syntax_node.to_ around > head then None
  else if greater_than && name = "JSXFragmentTag" then
    Some (Text.append close_tag_prefix tag_end)
  else if not greater_than && name = "JSXStartCloseTag" then
    let* empty = Syntax_node.parent around in
    if Syntax_node.from empty <> head - 2 then None
    else
      let* element = Syntax_node.parent empty in
      let* tag = Syntax_node.first_child element in
      if Syntax_node.name tag = "JSXFragmentTag" then Some tag_end
      else map (fun name -> Text.append name tag_end) (element_name state tag head)
  else if greater_than then
    let* tag = find_open_tag around in
    let after = State.Editor_state.slice_doc state ~from:head ~to_:(head + 2) () in
    if Syntax_node.name tag <> "JSXOpenTag"
       || starts_with after 0 ">" || starts_with after 0 "/>" || starts_with after 0 "</"
    then None
    else map (fun name -> Text.concat [ close_tag_prefix; name; tag_end ]) (element_name state tag head)
  else None

let close_tags ~language ~composing ~state ~from ~to_ text ~default_insert =
  let module Editor = State.Editor_state in
  let module Range = State.Selection_range in
  let module Transaction = State.Transaction in
  let greater_than = Text.equal text tag_end in
  if composing || Editor.read_only state || from <> to_
     || not (greater_than || (Text.length text = 1 && Text.get text 0 = Char.code '/'))
     || not (Language.is_active_at ~side:Editor.Language_data.Before language state from)
  then None
  else
    let base = default_insert () in
    let state = Transaction.state base in
    let tree = Language.syntax_tree state in
    let has_closing_tags = ref false in
    let close =
      Editor.change_by_range state (fun range ->
          let head = Range.head range in
          let unchanged = { Editor.range; changes = None; effects = [] } in
          let typed = Editor.slice_doc state ~from:(head - 1) ~to_:head () in
          if not (Text.equal text typed) then unchanged
          else
            let around = Tree.resolve_inner ~side:Tree.Left tree (head - 1) in
            match closing_tag state ~head ~greater_than around with
            | None -> unchanged
            | Some insert ->
                has_closing_tags := true;
                let range =
                  if greater_than then range
                  else Range.cursor ~assoc:(-1) (head + Text.length insert)
                in
                let changes =
                  State.Change_set.Edit
                    { from = head; to_ = None; insert = Some (State.Change_set.String insert) }
                in
                { Editor.range; changes = Some changes; effects = [] })
    in
    if not !has_closing_tags then None
    else
      let closing =
        Editor.update state
          [ close; Transaction.spec ~user_event:"input.complete" ~scroll_into_view:true () ]
      in
      Some (base, closing)
