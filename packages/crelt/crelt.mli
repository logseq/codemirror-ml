(** A portable port of crelt 1.0.7, copyright (C) 2020 Marijn Haverbeke. See
    LICENSE for the upstream MIT license. *)

type ('element, 'node, 'property) host = {
  create_element : string -> 'element;
  set_attribute : 'element -> string -> string -> unit;
  assign_property : 'element -> string -> 'property -> unit;
  create_text_node : string -> 'node;
  append_child : 'element -> 'node -> unit;
}
(** Synchronous host operations. A browser host uses the global document for
    both constructors and delegates attribute, property, and child mutations to
    the given element. The host owns validation and failures for these
    operations. *)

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

val create :
  ('element, 'node, 'property) host ->
  'element target ->
  ?attrs:(string * 'property attribute_value) list ->
  'node child list ->
  'element
(** Create the tagged element or reuse the existing element, and return that
    same element. Apply attributes in list order, then append children
    depth-first from left to right. Call [create_text_node] and [append_child]
    for each [Text], including the empty string. Skip [Omit] and [Empty].

    A host exception propagates immediately and previous effects remain in
    place.

    Traversal is linear in the number of attribute and child entries, with stack
    space proportional to child nesting depth.

    When adapting JavaScript arguments, the caller supplies own enumerable
    attribute entries in JavaScript enumeration order. Encode strings as
    [Attribute], null and undefined as [Omit] (or [Empty] for children), and
    other attribute values as [Property]. The typed child input describes
    supported children. A dynamic JavaScript wrapper is responsible for argument
    classification, getters, and raising [RangeError] at the position of an
    unsupported child. *)
