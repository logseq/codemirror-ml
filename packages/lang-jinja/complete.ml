(* Adapted from @codemirror/lang-jinja 6.0.1, src/complete.ts,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c.
   Copyright (C) 2025 by Marijn Haverbeke and others. See LICENSE. *)

module Completion = Codemirror_ml_autocomplete.Completion
module State = Codemirror_ml_state
module Language = Codemirror_ml_language.Language
open Lezer_common
module Node = Syntax_node

type ('view, 'node) config = {
  tags : ('view, 'node) Completion.t list;
  variables : ('view, 'node) Completion.t list;
  properties :
    (State.Utf16.t list ->
    State.Editor_state.t ->
    (State.Editor_state.t, 'view) Completion.context ->
    ('view, 'node) Completion.t list)
    option;
}

let default_config = { tags = []; variables = []; properties = None }

let filters =
  "abs attr batch capitalize center default dictsort escape filesizeformat first float \
   forceescape format groupby indent int items join last length list lower map max min \
   pprint random reject rejectattr replace reverse round safe select selectattr slice \
   sort string striptags sum title tojson trim truncate unique upper urlencode urlize wordcount \
   wordwrap xmlattr"

let functions =
  "boolean callable defined divisibleby eq escaped even filter float ge gt in integer \
   iterable le lower lt mapping ne none number odd sameas sequence string test undefined \
   upper range lipsum dict joiner namespace"

let globals =
  "loop super self true false varargs kwargs caller name arguments catch_kwargs catch_varargs caller"

let tags =
  "raw endraw filter endfilter trans pluralize endtrans with endwith autoescape endautoescape \
   if elif else endif for endfor call endcall block endblock set endset macro endmacro import \
   include break continue debug do extends"

let completions words ~kind =
  let utf16 text = State.Utf16.to_code_units (State.Utf16.of_utf8 text) in
  let kind = utf16 kind in
  List.map (fun word -> Completion.make ~kind (utf16 word))
    (String.split_on_char ' ' words)

let valid_character n =
  (n >= 65 && n <= 90) || (n >= 97 && n <= 122) || (n >= 48 && n <= 57)
  || n = 95 || (n >= 0xc0 && n <= 0xffff)

let word_before state pos =
  let doc = State.Editor_state.doc state in
  let line = State.Text.line_bounds_at doc pos in
  let start = max line.from (pos - 250) in
  let slice = State.Text.slice_string doc ~from:start ~to_:pos () in
  let rec scan i =
    if i > 0 && valid_character (State.Utf16.get slice (i - 1)) then scan (i - 1)
    else start + i
  in
  let from = scan (pos - start) in
  if from = pos then None else Some from

type target = Filter | Tag | Expression | Property of Node.t

let find_context { Completion.state; pos; activation; _ } =
  let node =
    Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree state) pos
    |> fun node -> Node.enter_unfinished_nodes_before node pos
  in
  let name = Node.name node in
  let before =
    match Node.child_before node pos with Some child -> Node.name child | None -> name
  in
  let explicit = activation = Completion.Explicit in
  let in_member parent = Node.name parent = "MemberExpression" in
  match (name, Node.parent node) with
  | "FilterName", _ -> Some (Filter, Node.from node)
  | _ when explicit && (before = "FilterOp" || before = "filter") ->
      Some (Filter, pos)
  | "TagName", _ -> Some (Tag, Node.from node)
  | _ when explicit && before = "{%" -> Some (Tag, pos)
  | "PropertyName", Some parent when in_member parent ->
      Some (Property parent, Node.from node)
  | ".", Some parent when in_member parent -> Some (Property parent, pos)
  | "MemberExpression", _ when before = "." -> Some (Property node, pos)
  | "VariableName", _ -> Some (Expression, Node.from node)
  | ("Comment" | "StringLiteral" | "NumberLiteral"), _ -> None
  | _ -> (
      match word_before state pos with
      | Some from -> Some (Expression, from)
      | None when explicit -> Some (Expression, pos)
      | None -> None)

let property_path state node =
  let slice node =
    State.Editor_state.slice_doc state ~from:(Node.from node) ~to_:(Node.to_ node) ()
  in
  let rec collect path node =
    match Node.get_child node (Node_type.Name "Expression") with
    | Some obj when Node.name obj = "VariableName" -> Some (slice obj :: path)
    | Some obj when Node.name obj = "MemberExpression" ->
        let path =
          match Node.get_child obj (Node_type.Name "PropertyName") with
          | Some name -> slice name :: path
          | None -> path
        in
        collect path obj
    | _ -> None
  in
  collect [] node

let source ?(config = default_config) () =
  let tags = config.tags @ completions tags ~kind:"keyword" in
  let expressions =
    config.variables @ completions functions ~kind:"function"
    @ completions globals ~kind:"keyword"
  in
  let filters = completions filters ~kind:"function" in
  let valid_for text ~from:_ ~to_:_ _ = Array.for_all valid_character text in
  fun context ->
    Completion.Immediate
      (Option.bind (find_context context) (fun (target, from) ->
           let options =
             match target with
             | Filter -> filters
             | Tag -> tags
             | Expression -> expressions
             | Property node -> (
                 match config.properties with
                 | None -> []
                 | Some provide -> (
                     match property_path context.state node with
                     | None -> []
                     | Some path -> provide path context.state context))
           in
           if options = [] then None
           else Some (Completion.result ~from ~valid_for options)))
