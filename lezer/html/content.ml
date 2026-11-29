(* Ported from @lezer/html 1.3.13 src/content.js at
   36d7e20ef97982ed97e27ab63151326b8ed2ba53. See LICENSE.upstream. *)

open Lezer_common
open Parser_data.Terms
module Attributes = Map.Make (String)
module Node = Syntax_node

type tag = {
  tag : string;
  attrs : (string Attributes.t -> bool) option;
  parser : Parser.t;
}

type attribute = { name : string; tag_name : string option; parser : Parser.t }

let term node = Node_type.id (Node.node_type node)
let child node id = Node.get_child node (Node_type.Id id)

let read input ~from ~to_ =
  if to_ <= from then "" else Input.Text.to_wtf8 (Input.read input ~from ~to_)

let read_node input node =
  read input ~from:(Node.from node) ~to_:(Node.to_ node)

let get_attrs open_tag input =
  Node.get_children open_tag (Node_type.Id t_Attribute)
  |> List.fold_left
       (fun attrs attribute ->
         match child attribute t_AttributeName with
         | None -> attrs
         | Some name ->
             let value =
               match child attribute t_AttributeValue with
               | Some quoted ->
                   read input
                     ~from:(Node.from quoted + 1)
                     ~to_:(Node.to_ quoted - 1)
               | None -> (
                   match child attribute t_UnquotedAttributeValue with
                   | Some unquoted -> read_node input unquoted
                   | None -> "")
             in
             Attributes.add (read_node input name) value attrs)
       Attributes.empty

let find_tag_name open_tag input =
  match child open_tag t_TagName with
  | Some name -> read_node input name
  | None -> " "

let matches_attrs attrs (rule : tag) =
  match rule.attrs with
  | None -> true
  | Some accepts -> accepts (Lazy.force attrs)

let tag_mount node input rules =
  match rules with
  | [] -> None
  | _ ->
      let attrs =
        lazy
          (match Option.bind (Node.parent node) Node.first_child with
          | Some open_tag -> get_attrs open_tag input
          | None -> Attributes.empty)
      in
      List.find_opt (matches_attrs attrs) rules
      |> Option.map (fun (rule : tag) ->
          Mix.{ parser = rule.parser; overlay = None; bracketed = true })

let overlay ~from ~to_ ~bracketed parser =
  if to_ <= from then None
  else
    Some
      Mix.
        { parser; overlay = Some (Ranges [ Range.make ~from ~to_ ]); bracketed }

let element_mount node input rules =
  match (rules, Node.first_child node) with
  | [], _ | _, None -> None
  | _, Some open_tag ->
      let name = find_tag_name open_tag input in
      let attrs = lazy (get_attrs open_tag input) in
      let to_ =
        match Node.last_child node with
        | Some close_tag when term close_tag = t_CloseTag -> Node.from close_tag
        | _ -> Node.to_ node
      in
      List.find_map
        (fun (rule : tag) ->
          if rule.tag = name && matches_attrs attrs rule then
            overlay ~from:(Node.to_ open_tag) ~to_ ~bracketed:false rule.parser
          else None)
        rules

let attribute_mount node input rules =
  match (Node.first_child node, Node.last_child node) with
  | Some name, Some value ->
      let tag_name =
        lazy
          (match Node.parent node with
          | Some open_tag -> find_tag_name open_tag input
          | None -> " ")
      in
      let matches = Attributes.find_opt (read_node input name) rules in
      Option.bind matches
        (List.find_map (fun (rule : attribute) ->
             let matches_tag =
               match rule.tag_name with
               | None | Some "" -> true
               | Some name -> name = Lazy.force tag_name
             in
             if matches_tag then
               let id = term value in
               if id = t_AttributeValue then
                 (* The pinned helper checks the syntax node's [isError]
                    field, which only exists on its type. The released helper
                    therefore drops this unit even on unterminated values. *)
                 overlay
                   ~from:(Node.from value + 1)
                   ~to_:(Node.to_ value - 1)
                   ~bracketed:true rule.parser
               else if id = t_UnquotedAttributeValue then
                 overlay ~from:(Node.from value) ~to_:(Node.to_ value)
                   ~bracketed:false rule.parser
               else None
             else None))
  | _ -> None

let configure_nesting ?(tags = []) ?(attributes = []) () =
  let script, style, textarea, other =
    List.fold_right
      (fun rule (script, style, textarea, other) ->
        match rule.tag with
        | "script" -> (rule :: script, style, textarea, other)
        | "style" -> (script, rule :: style, textarea, other)
        | "textarea" -> (script, style, rule :: textarea, other)
        | _ -> (script, style, textarea, rule :: other))
      tags ([], [], [], [])
  in
  let attributes =
    List.fold_right
      (fun rule by_name ->
        Attributes.update rule.name
          (function
            | None -> Some [ rule ] | Some rules -> Some (rule :: rules))
          by_name)
      attributes Attributes.empty
  in
  Mix.parse_mixed (fun node input ->
      let id = term node in
      if id = t_ScriptText then tag_mount node input script
      else if id = t_StyleText then tag_mount node input style
      else if id = t_TextareaText then tag_mount node input textarea
      else if id = t_Element && other <> [] then element_mount node input other
      else if id = t_Attribute && not (Attributes.is_empty attributes) then
        attribute_mount node input attributes
      else None)
