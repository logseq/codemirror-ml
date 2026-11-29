(* Port of crelt 1.0.7, copyright (C) 2020 Marijn Haverbeke.
   See LICENSE for the upstream MIT license. *)

type ('element, 'node, 'property) host = {
  create_element : string -> 'element;
  set_attribute : 'element -> string -> string -> unit;
  assign_property : 'element -> string -> 'property -> unit;
  create_text_node : string -> 'node;
  append_child : 'element -> 'node -> unit;
}

type 'element target = Tag of string | Existing of 'element

type 'property attribute_value =
  | Attribute of string
  | Property of 'property
  | Omit

type 'node child =
  | Text of string
  | Node of 'node
  | Children of 'node child list
  | Empty

let rec append_children host element = function
  | [] -> ()
  | child :: rest ->
      (match child with
      | Text text ->
          let node = host.create_text_node text in
          host.append_child element node
      | Node node -> host.append_child element node
      | Children nested -> append_children host element nested
      | Empty -> ());
      append_children host element rest

let rec apply_attributes host element = function
  | [] -> ()
  | (name, value) :: rest ->
      (match value with
      | Attribute text -> host.set_attribute element name text
      | Property value -> host.assign_property element name value
      | Omit -> ());
      apply_attributes host element rest

let create host target ?(attrs = []) children =
  let element =
    match target with
    | Tag tag -> host.create_element tag
    | Existing element -> element
  in
  apply_attributes host element attrs;
  append_children host element children;
  element
