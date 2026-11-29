(* Ported from @codemirror/lang-css src/complete.ts at 253b0baa868d87d0a57fd9e1ac5415b20881ccaf.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_state
open Codemirror_ml_autocomplete
open Lezer_common
module Language = Codemirror_ml_language.Language
module Node = Tree.Syntax_node
module Cursor = Tree.Tree_cursor

let code_units text = Utf16.to_code_units (Utf16.of_utf8 text)

let property_provider =
  Facet.define ~combine:(function [] -> fun () -> [] | first :: _ -> first) ()

let css_property_name name =
  let buffer = Buffer.create (String.length name) in
  String.iter
    (function
      | 'A' .. 'Z' as ch ->
          Buffer.add_char buffer '-';
          Buffer.add_char buffer (Stdlib.Char.lowercase_ascii ch)
      | ch -> Buffer.add_char buffer ch)
    name;
  Buffer.contents buffer

let property_names read =
  let cache = Atomic.make None in
  Facet.of_ property_provider (fun () ->
      match Atomic.get cache with
      | Some names -> names
      | None -> (
          match read () with
          | None -> []
          | Some names ->
              let names =
                names
                |> List.filter (function
                  | "cssText" | "cssFloat" -> false
                  | _ -> true)
                |> List.map css_property_name
                |> List.sort_uniq String.compare
                |> List.map (fun name ->
                    (code_units name, code_units (name ^ ": ")))
              in
              let cached = Some names in
              if Atomic.compare_and_set cache None cached then names
              else Option.value (Atomic.get cache) ~default:names))

let ascii_word code =
  (code >= 48 && code <= 57)
  || (code >= 65 && code <= 90)
  || (code >= 97 && code <= 122)
  || code = 95

let rec word_or_dash text pos =
  pos = Array.length text
  || ((ascii_word text.(pos) || text.(pos) = 45) && word_or_dash text (pos + 1))

let identifier text ~from:_ ~to_:_ _ =
  let length = Array.length text in
  length = 0
  ||
  let start = if text.(0) = 45 then 1 else 0 in
  start < length && ascii_word text.(start) && word_or_dash text (start + 1)

let variable text ~from:_ ~to_:_ _ =
  let length = Array.length text in
  length > 0
  && text.(0) = 45
  && (length = 1 || (text.(1) = 45 && word_or_dash text 2))

let slice doc node =
  Text.slice_string doc ~from:(Node.from node) ~to_:(Node.to_ node) ()

let var = Utf16.of_utf8 "var"
let dash = Utf16.of_utf8 "-"
let node_error node = Node_type.is_error (Node.node_type node)

let is_var_arg node doc =
  let node =
    if Node.name node = "(" || node_error node then
      Option.value (Node.parent node) ~default:node
    else node
  in
  Node.name node = "ArgList"
  &&
  match Option.bind (Node.parent node) Node.first_child with
  | Some callee when Node.name callee = "Callee" ->
      Utf16.equal (slice doc callee) var
  | _ -> false

let ast_top node =
  let rec climb current =
    if Node_type.is_top (Node.node_type current) then current
    else
      match Node.parent current with
      | Some parent -> climb parent
      | None -> node
  in
  climb node

let is_property_parent = function "Block" | "Styles" -> true | _ -> false

let rec in_block node =
  match Node.parent node with
  | Some parent -> Node.name parent = "Block" || in_block parent
  | None -> false

let include_anonymous = Tree.mode ~include_anonymous:true ()
let declaration = [ "Declaration" ]

let rec variable_names doc node is_variable cache =
  let collect f =
    let seen = Hashtbl.create 8 in
    let result = ref [] in
    let add label =
      let name = Input.Text.to_wtf8 label in
      if not (Hashtbl.mem seen name) then (
        Hashtbl.add seen name ();
        result := label :: !result)
    in
    f add;
    List.rev !result
  in
  if Node.to_ node - Node.from node > 4096 then (
    match Tree.Node_weak_map.get cache node with
    | Some names -> names
    | None ->
        let cursor = Node.cursor ~mode:include_anonymous node in
        let names =
          collect (fun add ->
              let rec children () =
                List.iter add
                  (variable_names doc (Cursor.node cursor) is_variable cache);
                if Cursor.next_sibling cursor then children ()
              in
              if Cursor.first_child cursor then children ())
        in
        Tree.Node_weak_map.set cache node names;
        names)
  else
    collect (fun add ->
        Cursor.iterate (Node.cursor node) ~enter:(fun cursor ->
            let node = Cursor.node cursor in
            if
              is_variable node
              && Cursor.match_context cursor declaration
              && Option.exists
                   (fun child -> Node.name child = ":")
                   (Node.next_sibling node)
            then add (slice doc node);
            true))

let options kind labels =
  let kind = code_units kind in
  List.map (fun label -> Completion.make ~kind (code_units label)) labels

let define_css_completion_source is_variable =
  let variable_cache =
    Domain.DLS.new_key (fun () -> Tree.Node_weak_map.create ())
  in
  {
    Editor.run =
      (fun _host ->
        let lazy_values =
          lazy
            (options "keyword" Completion_data.values
            @ options "constant" Completion_data.colors)
        in
        let lazy_classes =
          lazy (options "class" Completion_data.pseudo_classes)
        in
        let lazy_tags = lazy (options "type" Completion_data.tags) in
        let lazy_at_rules = lazy (options "keyword" Completion_data.at_rules) in
        let property_kind = code_units "property"
        and variable_kind = code_units "variable" in
        fun context ->
          let { Completion.state; pos; activation; _ } = context in
          let explicit = activation = Completion.Explicit in
          let doc = Editor_state.doc state in
          let node =
            Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree state) pos
          in
          let name = Node.name node and from = Node.from node in
          let is_dash =
            node_error node
            && from = Node.to_ node - 1
            && Utf16.equal (slice doc node) dash
          in
          let result ?(valid_for = identifier) from options =
            Completion.Immediate
              (Some (Completion.result ~from ~valid_for options))
          in
          let properties from =
            Editor_state.facet state property_provider ()
            |> List.map (fun (label, apply) ->
                Completion.make ~kind:property_kind
                  ~apply:(Completion.Insert_text apply) label)
            |> result from
          in
          if
            name = "PropertyName"
            || (is_dash || name = "TagName")
               && is_property_parent
                    (Node.name (Node.resolve node (Node.to_ node)))
          then properties from
          else if name = "ValueName" then result from (Lazy.force lazy_values)
          else if name = "PseudoClassName" then
            result from (Lazy.force lazy_classes)
          else if
            is_variable node || ((explicit || is_dash) && is_var_arg node doc)
          then
            let from = if is_variable node || is_dash then from else pos in
            variable_names doc (ast_top node) is_variable
              (Domain.DLS.get variable_cache)
            |> List.map (fun label ->
                Completion.make ~kind:variable_kind (Utf16.to_code_units label))
            |> result ~valid_for:variable from
          else if name = "TagName" then
            if in_block node then properties from
            else result from (Lazy.force lazy_tags)
          else if name = "AtKeyword" then result from (Lazy.force lazy_at_rules)
          else if not explicit then Completion.Immediate None
          else
            let above = Node.resolve node pos in
            let after_colon =
              Option.exists
                (fun child -> Node.name child = ":")
                (Node.child_before above pos)
            in
            match Node.name above with
            | "PseudoClassSelector" when after_colon ->
                result pos (Lazy.force lazy_classes)
            | "Declaration" when after_colon ->
                result pos (Lazy.force lazy_values)
            | "ArgList" -> result pos (Lazy.force lazy_values)
            | name when is_property_parent name -> properties pos
            | _ -> Completion.Immediate None);
  }

let css_completion_source =
  define_css_completion_source (fun node -> Node.name node = "VariableName")
