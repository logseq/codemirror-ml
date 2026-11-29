(* Adapted from @codemirror/lang-liquid 6.3.4 src/complete.ts at
   2afa0e21101505fdf5f433c14c5f757f90115179 (MIT, see LICENSE). *)

open Codemirror_ml_language
open Lezer_common
module Completion = Codemirror_ml_autocomplete.Completion
module State = Codemirror_ml_state
open State

type ('view, 'node) config = {
  tags : ('view, 'node) Completion.t list;
  filters : ('view, 'node) Completion.t list;
  variables : ('view, 'node) Completion.t list;
  properties :
    (Utf16.t list ->
    Editor_state.t ->
    (Editor_state.t, 'view) Completion.context ->
    ('view, 'node) Completion.t list)
    option;
}

type ('view, 'node) source =
  (Editor_state.t, 'view, 'node, Change_desc.t) Completion.source

let default_config = { tags = []; filters = []; variables = []; properties = None }

let completions =
  let text word = Utf16.to_code_units (Utf16.of_utf8 word) in
  fun kind words ->
    let kind = text kind in
    String.split_on_char ' ' words
    |> List.map (fun word -> Completion.make ~kind (text word))

let filters =
  "abs append at_least at_most capitalize ceil compact concat date default \
   divided_by downcase escape escape_once first floor join last lstrip map minus modulo \
   newline_to_br plus prepend remove remove_first replace replace_first reverse round rstrip \
   size slice sort sort_natural split strip strip_html strip_newlines sum times truncate \
   truncatewords uniq upcase url_decode url_encode where"

let tags =
  "cycle comment endcomment raw endraw echo increment decrement liquid if elsif \
   else endif unless endunless case endcase for endfor tablerow endtablerow break continue \
   assign capture endcapture render include"

let expressions = "empty forloop tablerowloop in with as"
let forloop_props = "first index index0 last length rindex"
let tablerowloop_props =
  "col col0 col_first col_last first index index0 last length rindex rindex0 row"

let word_char code =
  (code >= 48 && code <= 57) || (code >= 65 && code <= 90)
  || (code >= 97 && code <= 122) || code = 95 || code >= 0xc0

let word_start state pos =
  let line = Text.line_bounds_at (Editor_state.doc state) pos in
  let start = max line.from (pos - 250) in
  let prefix = Editor_state.slice_doc state ~from:start ~to_:pos () in
  let rec scan index =
    if index > 0 && word_char (Utf16.get prefix (index - 1)) then scan (index - 1)
    else start + index
  in
  scan (Utf16.length prefix)

type completion_context =
  | Filter of int
  | Tag of int
  | Property of int * Syntax_node.t
  | Expression of int

let find_context (context : (Editor_state.t, _) Completion.context) =
  let { Completion.state; pos; activation; _ } = context in
  let explicit = activation = Completion.Explicit in
  let left = Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree state) pos in
  let node = Syntax_node.enter_unfinished_nodes_before left pos in
  let name = Syntax_node.name node in
  let before =
    match Syntax_node.child_before node pos with
    | Some child -> Syntax_node.name child
    | None -> name
  in
  let member_parent =
    match Syntax_node.parent node with
    | Some parent when Syntax_node.name parent = "MemberExpression" -> Some parent
    | _ -> None
  in
  match (name, member_parent) with
  | "FilterName", _ -> Some (Filter (Syntax_node.from node))
  | _ when explicit && before = "|" -> Some (Filter pos)
  | "TagName", _ -> Some (Tag (Syntax_node.from node))
  | _ when explicit && before = "{%" -> Some (Tag pos)
  | "PropertyName", Some parent -> Some (Property (Syntax_node.from node, parent))
  | ".", Some parent -> Some (Property (pos, parent))
  | "MemberExpression", _ when before = "." -> Some (Property (pos, node))
  | "VariableName", _ -> Some (Expression (Syntax_node.from node))
  | _ ->
      let from = word_start state pos in
      if from < pos then Some (Expression from)
      else if
        explicit
        && name <> "CommentText" && name <> "StringLiteral"
        && name <> "NumberLiteral" && name <> "InlineComment"
      then Some (Expression pos)
      else None

let forloop = Utf16.of_utf8 "forloop"
let tablerowloop = Utf16.of_utf8 "tablerowloop"
let unknown_subscript = Utf16.of_utf8 "[]"

let resolve_properties ~forloop_options ~tablerowloop_options config context node =
  let state = context.Completion.state in
  let slice node =
    Editor_state.slice_doc state ~from:(Syntax_node.from node)
      ~to_:(Syntax_node.to_ node) ()
  in
  let expression = Node_type.Name "Expression" in
  let rec loop node path =
    match Syntax_node.get_child node expression with
    | None -> []
    | Some obj -> (
        match Syntax_node.name obj with
        | "VariableName" | "forloop" | "tablerowloop" -> (
            let name = slice obj in
            if Utf16.equal name forloop then
              if path = [] then forloop_options else []
            else if Utf16.equal name tablerowloop then
              if path = [] then tablerowloop_options else []
            else
              match config.properties with
              | None -> []
              | Some properties -> properties (name :: path) state context)
        | "MemberExpression" ->
            let path =
              match Syntax_node.get_child obj (Node_type.Name "PropertyName") with
              | Some name -> slice name :: path
              | None -> path
            in
            loop obj path
        | "SubscriptExpression" ->
            let part =
              match Syntax_node.get_children obj expression with
              | _ :: key :: _ when Syntax_node.name key = "StringLiteral" ->
                  Editor_state.slice_doc state ~from:(Syntax_node.from key + 1)
                    ~to_:(Syntax_node.to_ key - 1) ()
              | _ -> unknown_subscript
            in
            loop obj (part :: path)
        | _ -> [])
  in
  loop node []

let source ?(config = default_config) () =
  let filter_options = config.filters @ completions "function" filters in
  let tag_options = config.tags @ completions "keyword" tags in
  let expression_options = config.variables @ completions "keyword" expressions in
  let forloop_options = completions "property" forloop_props in
  let tablerowloop_options = completions "property" tablerowloop_props in
  let valid_for text ~from:_ ~to_:_ _ = Array.for_all word_char text in
  fun context ->
    let make from = function
      | [] -> Completion.Immediate None
      | options -> Completion.Immediate (Some (Completion.result ~from ~valid_for options))
    in
    match find_context context with
    | None -> Completion.Immediate None
    | Some (Filter from) -> make from filter_options
    | Some (Tag from) -> make from tag_options
    | Some (Expression from) -> make from expression_options
    | Some (Property (from, node)) ->
        make from (resolve_properties ~forloop_options ~tablerowloop_options config context node)

let percent = Utf16.of_utf8 "%"
let double_percent = Utf16.of_utf8 "%%"
let brace_pair = Utf16.of_utf8 "{}"

let close_percent_brace state ~from ~to_ text =
  if
    from <> to_ || not (Utf16.equal text percent) || from <= 0
    || from >= Text.length (Editor_state.doc state)
    || not (Utf16.equal (Editor_state.slice_doc state ~from:(from - 1) ~to_:(to_ + 1) ()) brace_pair)
  then None
  else
    let ranges =
      Editor_state.change_by_range state (fun range ->
          let from = Selection_range.from range in
          let to_ = Selection_range.to_ range in
          let changes =
            Change_set.Edit { from; to_ = Some to_; insert = Some (String double_percent) }
          in
          { range = Selection_range.cursor (from + 1); changes = Some changes; effects = [] })
    in
    Some
      (Editor_state.update state
         [ ranges; Transaction.spec ~scroll_into_view:true ~user_event:"input.type" () ])
