(* Port of CodeMirror lang-html src/complete.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_state
open Codemirror_ml_autocomplete
open Lezer_common
module Language = Codemirror_ml_language.Language
module Node = Syntax_node

let child name node = Node.get_child node (Node_type.Name name)

let element_name ?max doc element =
  match
    Option.bind (Option.bind element Node.first_child) (child "TagName")
  with
  | None -> Utf16.empty
  | Some name ->
      let to_ =
        match max with
        | Some max -> min max (Node.to_ name)
        | None -> Node.to_ name
      in
      Text.slice_string doc ~from:(Node.from name) ~to_ ()

let rec find_parent_element ?(skip = false) = function
  | None -> None
  | Some node as element ->
      if Node.name node <> "Element" then
        find_parent_element ~skip (Node.parent node)
      else if skip then find_parent_element (Node.parent node)
      else element

let allowed_children doc schema tree =
  Schema.allowed_children schema (element_name doc (find_parent_element tree))

let open_tags doc tree =
  let from = Node.from tree and at_end_tag = Node.name tree = "EndTag" in
  let rec collect seen names = function
    | Some parent when not (Node_type.is_top (Node.node_type parent)) ->
        let name = element_name doc (Some parent) in
        let has_name = Utf16.length name > 0 in
        if
          has_name
          && Option.exists
               (fun n -> Node.name n = "CloseTag")
               (Node.last_child parent)
        then List.rev names
        else
          let seen, names =
            if
              has_name
              && (not (Schema.Names.mem name seen))
              && (at_end_tag
                 || Option.exists
                      (fun n -> from >= Node.to_ n)
                      (Node.first_child parent))
            then (Schema.Names.add name seen, name :: names)
            else (seen, names)
          in
          collect seen names (find_parent_element (Node.parent parent))
    | _ -> List.rev names
  in
  collect Schema.Names.empty [] (find_parent_element (Some tree))

let code = Stdlib.Char.code
let open_angle = Utf16.of_utf8 "<"
let close_angle = Utf16.of_utf8 ">"
let slash = Utf16.of_utf8 "/"
let open_close = Utf16.of_utf8 "</"

let is_identifier = function
  | 0x2d | 0x2e | 0x3a | 0x5f -> true
  | c ->
      (c >= 0x30 && c <= 0x39)
      || (c >= 0x41 && c <= 0x5a)
      || (c >= 0x61 && c <= 0x7a)
      || c >= 0xb7

let rec identifier_from text index =
  index = Array.length text
  || (is_identifier text.(index) && identifier_from text (index + 1))

let after_slash text index =
  if index < Array.length text && text.(index) = code '/' then index + 1
  else index

let identifier text ~from:_ ~to_:_ _ = identifier_from text 0

let tag_identifier text ~from:_ ~to_:_ _ =
  identifier_from text (after_slash text 0)

let start_tag_identifier text ~from:_ ~to_:_ _ =
  Array.length text > 0
  && text.(0) = code '<'
  && identifier_from text (after_slash text 1)

let kind_type = Utf16.to_code_units (Utf16.of_utf8 "type")
let kind_property = Utf16.to_code_units (Utf16.of_utf8 "property")
let kind_constant = Utf16.to_code_units (Utf16.of_utf8 "constant")

let candidate ?apply ?boost ~kind label =
  Completion.make ~kind
    ?apply:
      (Option.map
         (fun text -> Completion.Insert_text (Utf16.to_code_units text))
         apply)
    ?boost
    (Utf16.to_code_units label)

let closing_end state to_ =
  (* The unanchored upstream /\s*>/ succeeds whenever this slice contains >. *)
  let lookahead = Editor_state.slice_doc state ~from:to_ ~to_:(to_ + 5) () in
  let rec has_angle i =
    i < Utf16.length lookahead
    && (Utf16.get lookahead i = code '>' || has_angle (i + 1))
  in
  if has_angle 0 then Utf16.empty else close_angle

let close_tag_candidates doc tree ~label ~apply =
  List.mapi
    (fun i tag ->
      candidate ~kind:kind_type
        ~boost:(Float.of_int (99 - i))
        ?apply:(apply tag) (label tag))
    (open_tags doc tree)

let complete_tag state doc schema tree ~from ~to_ =
  let parent =
    find_parent_element
      ~skip:(Node.name tree = "StartTag" || Node.name tree = "TagName")
      (Some tree)
  in
  let opening =
    List.map (candidate ~kind:kind_type) (allowed_children doc schema parent)
  in
  let end_ = closing_end state to_ in
  let label = Utf16.append slash in
  let closing =
    close_tag_candidates doc tree ~label ~apply:(fun tag ->
        Some (Utf16.append (label tag) end_))
  in
  Completion.result ~from ~to_ ~valid_for:tag_identifier (opening @ closing)

let complete_close_tag state doc tree ~from ~to_ =
  let end_ = closing_end state to_ in
  Completion.result ~from ~to_ ~valid_for:identifier
    (close_tag_candidates doc tree ~label:Fun.id ~apply:(fun tag ->
         Some (Utf16.append tag end_)))

let complete_start_tag doc schema tree pos =
  let opening =
    List.map
      (fun tag -> candidate ~kind:kind_type (Utf16.append open_angle tag))
      (allowed_children doc schema (Some tree))
  in
  let closing =
    close_tag_candidates doc tree
      ~label:(fun tag -> Utf16.concat [ open_close; tag; close_angle ])
      ~apply:(fun _ -> None)
  in
  Completion.result ~from:pos ~to_:pos ~valid_for:start_tag_identifier
    (opening @ closing)

let complete_attr_name doc schema tree ~from ~to_ =
  let tag = element_name doc (find_parent_element (Some tree)) in
  Completion.result ~from ~to_ ~valid_for:identifier
    (List.map
       (candidate ~kind:kind_property)
       (Schema.attribute_names schema tag))

(* The whitespace and punctuation excluded by the upstream unquoted-value
   predicate. JavaScript's \s includes BOM and excludes NEL. *)
let is_unquoted_value = function
  | 0x09 | 0x0a | 0x0b | 0x0c | 0x0d | 0x20 | 0x22 | 0x27 | 0x3c | 0x3d | 0x3e
  | 0xa0 | 0x1680 | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      false
  | c -> c < 0x2000 || c > 0x200a

let double_quote = Utf16.of_utf8 "\""
let single_quote = Utf16.of_utf8 "'"

let complete_attr_value state doc schema tree ~from ~to_ =
  let values =
    Option.bind
      (Option.bind (Node.parent tree) (child "AttributeName"))
      (fun name_node ->
        let name =
          Editor_state.slice_doc state ~from:(Node.from name_node)
            ~to_:(Node.to_ name_node) ()
        in
        let tag = element_name doc (find_parent_element (Some tree)) in
        Schema.attribute_values schema ~tag name)
  in
  match values with
  | None -> Completion.result ~from ~to_ []
  | Some values ->
      let first =
        Editor_state.slice_doc state ~from ~to_:(min to_ (from + 1)) ()
      in
      let from, prefix, suffix, allowed =
        if Utf16.equal first double_quote || Utf16.equal first single_quote then
          let next = Editor_state.slice_doc state ~from:to_ ~to_:(to_ + 1) () in
          let suffix = if Utf16.equal next first then Utf16.empty else first in
          let quote_code = Utf16.get first 0 in
          (from + 1, Utf16.empty, suffix, fun c -> c <> quote_code)
        else (from, double_quote, double_quote, is_unquoted_value)
      in
      let valid_for text ~from:_ ~to_:_ _ = Array.for_all allowed text in
      Completion.result ~from ~to_ ~valid_for
        (List.map
           (fun value ->
             candidate ~kind:kind_constant
               ~apply:(Utf16.concat [ prefix; value; suffix ])
               value)
           values)

let rec recover_before tree around pos =
  if tree == around then
    match Node.child_before tree pos with
    | Some before -> (
        match Node.last_child before with
        | Some last
          when Node_type.is_error (Node.node_type last)
               && Node.from last = Node.to_ last ->
            recover_before before before (Node.from last)
        | _ -> (tree, around))
    | None -> (tree, around)
  else (tree, around)

let complete schema context =
  let { Completion.state; pos; activation; _ } = context in
  let doc = Editor_state.doc state in
  let tree =
    Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree state) pos
  in
  let tree, around = recover_before tree (Node.resolve tree pos) pos in
  let result =
    match Node.name tree with
    | "TagName" ->
        let from = Node.from tree in
        if
          Option.exists
            (fun parent ->
              String.ends_with ~suffix:"CloseTag" (Node.name parent))
            (Node.parent tree)
        then Some (complete_close_tag state doc tree ~from ~to_:pos)
        else Some (complete_tag state doc schema tree ~from ~to_:pos)
    | "StartTag" | "IncompleteTag" ->
        Some (complete_tag state doc schema tree ~from:pos ~to_:pos)
    | "StartCloseTag" | "IncompleteCloseTag" ->
        Some (complete_close_tag state doc tree ~from:pos ~to_:pos)
    | ("OpenTag" | "SelfClosingTag" | "AttributeName") as name ->
        let from = if name = "AttributeName" then Node.from tree else pos in
        Some (complete_attr_name doc schema tree ~from ~to_:pos)
    | ("Is" | "AttributeValue" | "UnquotedAttributeValue") as name ->
        let from = if name = "Is" then pos else Node.from tree in
        Some (complete_attr_value state doc schema tree ~from ~to_:pos)
    | _ when activation = Completion.Explicit -> (
        match Node.name around with
        | "Element" | "Text" | "Document" ->
            Some (complete_start_tag doc schema tree pos)
        | _ -> None)
    | _ -> None
  in
  Completion.Immediate result

let source schema =
  { Editor.run = (fun _host context -> complete schema context) }
