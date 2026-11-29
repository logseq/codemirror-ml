(* Adapted from @codemirror/lang-javascript 6.2.5, src/complete.ts,
   a202a000e8d3d107d1c340db933d9f09a828308a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Lezer_common
module Completion = Codemirror_ml_autocomplete.Completion
module Language = Codemirror_ml_language.Language
module State = Codemirror_ml_state
module Doc = State.Editor_state
module Utf16 = State.Utf16
module Cursor = Tree_cursor
module Node = Syntax_node

type ('view, 'node) source = ('view, 'node) Codemirror_ml_autocomplete.Editor.editor_source

type cached_completion = { item : 'view 'node. ('view, 'node) Completion.t }

let cache : cached_completion list Node_weak_map.t = Node_weak_map.create ()

let cache_completion ?boost ~kind label =
  let item = Completion.make ?boost ~kind label in
  (* Each field that mentions host types is absent or uses the default so
     the same immutable completion can be reused by any host. *)
  let item = { item with info = None; apply = Default_label; section = None } in
  { item }

let scope_node = function
  | "Script" | "Block" | "FunctionExpression" | "FunctionDeclaration"
  | "ArrowFunction" | "MethodDeclaration" | "ForStatement" -> true
  | _ -> false

let function_kind = Utf16.to_code_units (Utf16.of_utf8 "function")
let class_kind = Utf16.to_code_units (Utf16.of_utf8 "class")
let constant_kind = Utf16.to_code_units (Utf16.of_utf8 "constant")
let type_kind = Utf16.to_code_units (Utf16.of_utf8 "type")
let namespace_kind = Utf16.to_code_units (Utf16.of_utf8 "namespace")
let variable_kind = Utf16.to_code_units (Utf16.of_utf8 "variable")

let read state node = Doc.slice_doc state ~from:(Node.from node) ~to_:(Node.to_ node) ()
let variable_definition = Node_type.Name "VariableDefinition"
let function_context = [ "FunctionDeclaration" ]
let include_anonymous = Tree.mode ~include_anonymous:true ()

let rec get_scope state node =
  match Node_weak_map.get cache node with
  | Some completions -> completions
  | None ->
      let definitions = ref [] in
      let define from to_ kind =
        let label = Utf16.to_code_units (Doc.slice_doc state ~from ~to_ ()) in
        definitions := cache_completion ~kind label :: !definitions
      in
      let define_id cursor kind =
        let id = Node.get_child (Cursor.node cursor) variable_definition in
        Option.iter (fun id -> define (Node.from id) (Node.to_ id) kind) id;
        false
      in
      let top = ref true in
      let enter cursor =
        if !top then (
          top := false;
          true)
        else
          match Cursor.name cursor with
          | "FunctionDeclaration" -> define_id cursor function_kind
          | "ClassDeclaration" -> define_id cursor class_kind
          | "ClassExpression" -> false
          | "EnumDeclaration" -> define_id cursor constant_kind
          | "TypeAliasDeclaration" -> define_id cursor type_kind
          | "NamespaceDeclaration" -> define_id cursor namespace_kind
          | "VariableDefinition" ->
              if not (Cursor.match_context_reversed cursor function_context) then
                define (Cursor.from cursor) (Cursor.to_ cursor) variable_kind;
              true
          | "TypeDefinition" ->
              define (Cursor.from cursor) (Cursor.to_ cursor) type_kind;
              true
          | "" when Cursor.to_ cursor - Cursor.from cursor > 8192 ->
              definitions := List.rev_append (get_scope state (Cursor.node cursor)) !definitions;
              false
          | name -> not (scope_node name)
      in
      Cursor.iterate ~enter (Node.cursor ~mode:include_anonymous node);
      let completions = List.rev !definitions in
      Node_weak_map.set cache node completions;
      completions

let identifier_unit code =
  (0x30 <= code && code <= 0x39)
  || (0x41 <= code && code <= 0x5a)
  || (0x61 <= code && code <= 0x7a)
  || code = 0x24 || code = 0x5f || code >= 0xa1

let identifier text = Array.length text > 0 && Array.for_all identifier_unit text

let dont_complete = function
  | "TemplateString" | "String" | "RegExp" | "LineComment" | "BlockComment"
  | "VariableDefinition" | "TypeDefinition" | "Label"
  | "PropertyDefinition" | "PropertyName" | "PrivatePropertyDefinition"
  | "PrivatePropertyName" | "JSXText" | "JSXAttributeValue" | "JSXOpenTag"
  | "JSXCloseTag" | "JSXSelfClosingTag" | "." | "?." -> true
  | _ -> false

let inner_node (context : (_, _) Completion.context) =
  Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree context.state) context.pos

let completable_word state node =
  Node.name node = "VariableName"
  || (Node.to_ node - Node.from node < 20
     && identifier (Utf16.to_code_units (read state node)))

let valid_for text ~from:_ ~to_:_ _state = identifier text

let if_completable source context =
  let rec check node =
    if dont_complete (Node.name node) then Completion.Immediate None
    else if Node_type.is_top (Node.node_type node) then source context
    else match Node.parent node with Some parent -> check parent | None -> source context
  in
  check (inner_node context)

let local_completion_source (context : (_, _) Completion.context) =
  let inner = inner_node context in
  Completion.Immediate
    (if dont_complete (Node.name inner) then None
     else
       let is_word = completable_word context.state inner in
       if not is_word && context.activation = Completion.Implicit then None
       else
         let rec gather options = function
           | None -> List.rev options
           | Some node ->
               let options =
                 if scope_node (Node.name node) then
                   List.fold_left
                     (fun options { item } -> item :: options)
                     options (get_scope context.state node)
                 else options
               in
               gather options (Node.parent node)
         in
         let from = if is_word then Node.from inner else context.pos in
         Some (Completion.result ~valid_for ~from (gather [] (Some inner))))

type path = { path : Utf16.t list; name : Utf16.t }

let path_for state member name =
  let rec walk path member =
    match Node.first_child member with
    | Some obj when Node.name obj = "VariableName" ->
        Some { path = read state obj :: path; name }
    | Some obj when Node.name obj = "MemberExpression" -> (
        match Node.last_child obj with
        | Some prop when Node.name prop = "PropertyName" -> walk (read state prop :: path) obj
        | _ -> None)
    | _ -> None
  in
  walk [] member

let completion_path (context : (_, _) Completion.context) =
  let inner = inner_node context in
  let state = context.state in
  match Node.name inner with
  | "PropertyName" -> Option.bind (Node.parent inner) (fun member -> path_for state member (read state inner))
  | ("." | "?.") -> (
      match Node.parent inner with
      | Some member when Node.name member = "MemberExpression" -> path_for state member Utf16.empty
      | _ -> None)
  | name when dont_complete name -> None
  | _ when completable_word state inner -> Some { path = []; name = read state inner }
  | "MemberExpression" -> path_for state inner Utf16.empty
  | _ when context.activation = Completion.Explicit -> Some { path = []; name = Utf16.empty }
  | _ -> None

module type Scope = sig
  type t

  val equal : t -> t -> bool
  val hash : t -> int
  val own_property_names : t -> Utf16.t list
  val prototype : t -> t option
  val read : t -> Utf16.t -> t
  val is_function : t -> bool
  val is_truthy : t -> bool
end

module Scope_completion (Scope : Scope) = struct
  module Cache = Hashtbl.Make (Scope)

  let method_kind = Utf16.to_code_units (Utf16.of_utf8 "method")
  let property_kind = Utf16.to_code_units (Utf16.of_utf8 "property")
  let is_uppercase code = 0x41 <= code && code <= 0x5a
  let is_digit code = 0x30 <= code && code <= 0x39

  let property_unit code =
    is_uppercase code
    || (0x61 <= code && code <= 0x7a)
    || code = 0x24 || code = 0x5f || (0xaa <= code && code <= 0xffdc)

  let property_name label =
    Array.length label > 0
    && property_unit label.(0)
    && Array.for_all (fun code -> property_unit code || is_digit code) label

  let enumerate original ~top =
    let seen = Hashtbl.create 16 in
    let rec walk obj depth options =
      let options =
        List.fold_left
          (fun options property ->
            let label = Utf16.to_code_units property in
            if not (property_name label) || Hashtbl.mem seen label then options
            else (
              Hashtbl.add seen label ();
              match Scope.read original property with
              | exception _ -> options
              | value ->
                  let kind =
                    if Scope.is_function value then (
                      if is_uppercase label.(0) then class_kind
                      else if top then function_kind else method_kind)
                    else if top then variable_kind else property_kind
                  in
                  cache_completion ~kind ~boost:(-. Float.of_int depth) label :: options))
          options (Scope.own_property_names obj)
      in
      match Scope.prototype obj with
      | None -> List.rev options
      | Some prototype -> walk prototype (depth + 1) options
    in
    walk original 0 []

  let source scope =
    let cache = Cache.create 8 in
    let rec enter target = function
      | [] -> Some target
      | step :: path ->
          let next = Scope.read target step in
          if Scope.is_truthy next then enter next path else None
    in
    let run _host (context : (_, _) Completion.context) =
      Completion.Immediate
        (let ( let* ) = Option.bind in
         let* { path; name } = completion_path context in
         let* target = enter scope path in
         let properties =
           match Cache.find_opt cache target with
           | Some properties -> properties
           | None ->
               let properties = enumerate target ~top:(path = []) in
               Cache.add cache target properties;
               properties
         in
         let from = context.pos - Utf16.length name in
         let options =
           List.map (fun { item } -> item) properties
         in
         Some (Completion.result ~valid_for ~from options))
    in
    { Codemirror_ml_autocomplete.Editor.run }
end
