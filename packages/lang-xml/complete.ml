(* Ported from @codemirror/lang-xml 6.1.0 src/complete.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_autocomplete
open Codemirror_ml_state
module Language = Codemirror_ml_language.Language
module Node = Lezer_common.Syntax_node
module Node_type = Lezer_common.Node_type
module Name_map = Map.Make (String)

type completion = {
  fields :
    'view 'node.
    ('view, 'node) Editor.host -> ('view, 'node) Completion.t ->
    ('view, 'node) Completion.t;
}

type attribute_value =
  | Value of Utf16.t
  | Value_completion of Utf16.t * completion

type attr_spec = {
  name : Utf16.t;
  values : attribute_value list option;
  global : bool;
  completion : completion option;
}

type attribute = Attribute_name of Utf16.t | Attribute_spec of attr_spec

type element_spec = {
  name : Utf16.t;
  children : Utf16.t list option;
  text_content : Utf16.t list;
  top : bool;
  attributes : attribute list;
  completion : completion option;
}

let attr ?values ?(global = false) ?completion name =
  { name; values; global; completion }

let element ?children ?(text_content = []) ?(top = false) ?(attributes = [])
    ?completion name =
  { name; children; text_content; top; attributes; completion }

let units str = Utf16.(to_code_units (of_utf8 str))
let name_key = Lezer_common.Input.Text.to_wtf8
let tag_name = Node_type.Name "TagName"
let attribute_name = Node_type.Name "AttributeName"
let attribute = Node_type.Name "Attribute"

let name_of doc selector node =
  match Node.get_child node selector with
  | None -> Utf16.empty
  | Some name -> Text.slice_string doc ~from:(Node.from name) ~to_:(Node.to_ name) ()

let element_name doc node =
  match Option.bind node Node.first_child with
  | Some tag when Node.name tag = "OpenTag" -> name_of doc tag_name tag
  | _ -> Utf16.empty

let attr_name doc tag pos =
  Node.get_children tag attribute
  |> List.find_opt (fun attr -> Node.from attr <= pos && Node.to_ attr >= pos)
  |> Option.map (name_of doc attribute_name)
  |> Option.value ~default:Utf16.empty

let rec parent_element node =
  match Node.parent node with
  | Some parent when Node.name parent = "Element" -> Some parent
  | Some parent -> parent_element parent
  | None -> None

type location_kind =
  | Open_tag of Node.t option
  | Close_tag of Node.t option
  | Attr_name of Node.t
  | Attr_value of Node.t
  | Tag of Node.t option

let find_location state pos =
  let at = Lezer_common.Tree.resolve_inner ~side:Left (Language.syntax_tree state) pos in
  let rec enclosing_tag node =
    match Node.parent node with
    | None -> None
    | Some parent -> (
        match Node.name node with
        | "OpenTag" | "CloseTag" | "SelfClosingTag" | "MismatchedCloseTag" ->
            Some (node, parent)
        | _ -> enclosing_tag parent)
  in
  let ends_in_error node =
    Option.exists
      (fun last -> Node_type.is_error (Node.node_type last))
      (Node.last_child node)
  in
  match enclosing_tag at with
  | Some (tag, element) when Node.to_ tag > pos || ends_in_error tag -> (
      match Node.name at with
      | "TagName" ->
          let kind =
            if Node.name tag = "CloseTag" || Node.name tag = "MismatchedCloseTag"
            then Close_tag (Some element)
            else Open_tag (parent_element element)
          in
          Some (Node.from at, kind)
      | "AttributeName" -> Some (Node.from at, Attr_name tag)
      | "AttributeValue" -> Some (Node.from at, Attr_value tag)
      | _ -> (
          let before =
            if at == tag || Node.name at = "Attribute" then Node.child_before at pos
            else Some at
          in
          match before with
          | Some node -> (
              match Node.name node with
              | "StartTag" -> Some (pos, Open_tag (parent_element element))
              | "StartCloseTag" when Node.to_ node <= pos ->
                  Some (pos, Close_tag (Some element))
              | "Is" -> Some (pos, Attr_value tag)
              | _ -> Some (pos, Attr_name tag))
          | None -> None))
  | _ when Node.name at = "StartCloseTag" ->
      Some (pos, Close_tag (Node.parent at))
  | _ ->
      let rec at_boundary node =
        match Node.parent node with
        | Some parent when Node.to_ node = pos && not (ends_in_error node) ->
            at_boundary parent
        | _ -> node
      in
      let node = at_boundary at in
      match Node.name node with
      | "Element" -> Some (pos, Tag (Some node))
      | "Text" | "Document" -> Some (pos, Tag (parent_element node))
      | _ -> None

let identifier = function
  | 45 | 46 | 58 | 95 -> true
  | n ->
      (n >= 48 && n <= 57) || (n >= 65 && n <= 90) || (n >= 97 && n <= 122)
      || n >= 0xb7

let valid_identifier text ~from:_ ~to_:_ _ = Array.for_all identifier text

let valid_value text ~from:_ ~to_:_ _ =
  let length = Array.length text in
  let rec loop i =
    i = length || (text.(i) = 34 && i = length - 1)
    || (text.(i) <> 34 && loop (i + 1))
  in
  length > 0 && text.(0) = 34 && loop 1

let valid_tag text ~from:_ ~to_:_ _ =
  let length = Array.length text in
  let rec loop i = i = length || (identifier text.(i) && loop (i + 1)) in
  length > 0 && text.(0) = 60
  && loop (if length > 1 && text.(1) = 47 then 2 else 1)

let decorate host ?(kind = "type") ?completion label =
  let label = Utf16.to_code_units label in
  let base = Completion.make ~kind:(units kind) label in
  match completion with
  | None -> base
  | Some completion -> { (completion.fields host base) with label }

let surrounded before name after =
  Utf16.concat [ Utf16.of_utf8 before; name; Utf16.of_utf8 after ]

let attr_completion host (spec : attr_spec) =
  decorate host ~kind:"property" ?completion:spec.completion spec.name

let value_completion host = function
  | Value name -> decorate host ~kind:"constant" (surrounded "\"" name "\"")
  | Value_completion (name, completion) ->
      let base = Completion.make (Utf16.to_code_units name) in
      let custom = completion.fields host base in
      let label = custom.label in
      if Array.length label > 0 && label.(0) = 34 then custom
      else
        let quoted = surrounded "\"" (Utf16.of_code_units label) "\"" in
        { custom with label = Utf16.to_code_units quoted }

type ('view, 'node) element = {
  regular : ('view, 'node) Completion.t;
  open_ : ('view, 'node) Completion.t;
  close : ('view, 'node) Completion.t;
  close_name : ('view, 'node) Completion.t;
  attrs : ('view, 'node) Completion.t list;
  values : ('view, 'node) Completion.t list Name_map.t;
  text : ('view, 'node) Completion.t list;
}

let compile host element_specs attr_specs =
  let with_values values (spec : attr_spec) =
    match spec.values with
    | None -> values
    | Some items ->
        Name_map.add (name_key spec.name) (List.map (value_completion host) items)
          values
  in
  let attrs, global_attrs, attr_values =
    let add (attrs, global, values) (spec : attr_spec) =
      let key = name_key spec.name in
      let item = attr_completion host spec in
      (* A string reference resolves to the first matching attribute. *)
      let attrs = if Name_map.mem key attrs then attrs else Name_map.add key item attrs in
      (attrs, (if spec.global then item :: global else global), with_values values spec)
    in
    List.fold_left add (Name_map.empty, [], Name_map.empty) attr_specs
  in
  let global_attrs = List.rev global_attrs in
  let register (spec : element_spec) =
    let add (attrs_rev, values) = function
      | Attribute_name name ->
          let item =
            match Name_map.find_opt (name_key name) attrs with
            | Some item -> item
            | None -> decorate host ~kind:"property" name
          in
          (item :: attrs_rev, values)
      | Attribute_spec spec -> (attr_completion host spec :: attrs_rev, with_values values spec)
    in
    let attrs_rev, values = List.fold_left add ([], attr_values) spec.attributes in
    let regular = decorate host ?completion:spec.completion spec.name in
    let with_label before after =
      { regular with label = Utf16.to_code_units (surrounded before spec.name after) }
    in
    {
      regular;
      open_ = with_label "<" "";
      close = { (with_label "</" ">") with boost = Some 2. };
      close_name = with_label "" ">";
      attrs = global_attrs @ List.rev attrs_rev;
      values;
      text = List.map (decorate host ~kind:"text") spec.text_content;
    }
  in
  let elements = List.map register element_specs in
  let by_name =
    List.fold_left2
      (fun map (spec : element_spec) elt -> Name_map.add (name_key spec.name) elt map)
      Name_map.empty element_specs elements
  in
  let all_tops = List.filter_map (fun (spec, elt) -> if spec.top then Some elt else None)
      (List.combine element_specs elements) in
  let top = if all_tops = [] then elements else all_tops in
  let children =
    List.fold_left
      (fun map (spec : element_spec) ->
        let choices =
          match spec.children with
          | None -> elements
          | Some names ->
              List.filter_map (fun name -> Name_map.find_opt (name_key name) by_name) names
        in
        Name_map.add (name_key spec.name) choices map)
      Name_map.empty element_specs
  in
  (by_name, children, elements, top, global_attrs, attr_values)

let for_host element_specs attr_specs host =
  let by_name, children, all_elements, top_elements, global_attrs, attr_values =
    compile host element_specs attr_specs
  in
  let find name = Name_map.find_opt (name_key name) by_name in
  let allowed_children name =
    Option.value ~default:all_elements (Name_map.find_opt (name_key name) children)
  in
  let whitespace = Xml_text.is_whitespace in
  fun (cx : (_, _) Completion.context) ->
    let doc = Editor_state.doc cx.state in
    let suffix code =
      cx.pos < Text.length doc
      && Utf16.get (Text.slice_string doc ~from:cx.pos ~to_:(cx.pos + 1) ()) 0 = code
    in
    let complete from kind =
      let result ?to_ valid_for options = Some (Completion.result ?to_ ~valid_for ~from options) in
      match kind with
      | Open_tag context ->
          let parent = element_name doc context in
          let choices = if Utf16.length parent = 0 then top_elements else allowed_children parent in
          result valid_identifier (List.map (fun elt -> elt.regular) choices)
      | Close_tag context ->
          let parent = element_name doc context in
          if Utf16.length parent = 0 then None
          else
            let option =
              match find parent with
              | Some elt -> elt.close_name
              | None -> decorate host (surrounded "" parent ">")
            in
            result ~to_:(cx.pos + Bool.to_int (suffix 62)) valid_identifier [ option ]
      | Attr_name tag ->
          let parent = find (name_of doc tag_name tag) in
          let choices = match parent with Some elt -> elt.attrs | None -> global_attrs in
          result valid_identifier choices
      | Attr_value tag -> (
          let attribute = attr_name doc tag from in
          if Utf16.length attribute = 0 then None
          else
            let values =
              match find (name_of doc tag_name tag) with
              | Some elt -> elt.values
              | None -> attr_values
            in
            match Name_map.find_opt (name_key attribute) values with
            | None | Some [] -> None
            | Some items ->
                result ~to_:(cx.pos + Bool.to_int (suffix 34)) valid_value items)
      | Tag _ when cx.activation = Completion.Implicit -> None
      | Tag context ->
          let parent = element_name doc context in
          let spec = find parent in
          let has_close =
            match Option.bind context Node.last_child with
            | Some last when Node.name last = "CloseTag" ->
                Utf16.equal (name_of doc tag_name last) parent
            | _ -> false
          in
          let closing =
            if Utf16.length parent = 0 || has_close then []
            else
              match spec with
              | Some elt -> [ elt.close ]
              | None ->
                  let item = decorate host (surrounded "</" parent ">") in
                  [ { item with boost = Some 2. } ]
          in
          let choices =
            match (spec, context) with
            | Some _, _ -> allowed_children parent
            | None, Some _ -> all_elements
            | None, None -> top_elements
          in
          let text =
            match (spec, Option.bind context Node.first_child) with
            | Some { text = (_ :: _ as items); _ }, Some tag
              when Node.to_ tag > cx.pos - 20 ->
                let prefix = Editor_state.slice_doc cx.state ~from:(Node.to_ tag) ~to_:cx.pos () in
                let rec only_space i =
                  i = Utf16.length prefix || (whitespace (Utf16.get prefix i) && only_space (i + 1))
                in
                if only_space 0 then items else []
            | _ -> []
          in
          result valid_tag (closing @ List.map (fun elt -> elt.open_) choices @ text)
    in
    Completion.Immediate
      (Option.bind (find_location cx.state cx.pos) (fun (from, kind) -> complete from kind))

let complete_from_schema elements attrs =
  { Editor.run = (fun host -> for_host elements attrs host) }
