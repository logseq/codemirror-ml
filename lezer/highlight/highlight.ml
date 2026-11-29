(* Ported from @lezer/highlight src/highlight.ts at
   411321ba47cffc8845e79e1a3c773e0bcaf8b5b5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT license. *)

module Tag = struct
  type modifier = { id : int; name : string option }

  let compare_modifier (a : modifier) (b : modifier) = Int.compare a.id b.id

  module Modifier_map = Map.Make (struct
    type t = modifier list

    let compare = List.compare compare_modifier
  end)

  type t = {
    base : base;
    modifiers : modifier list;
    specificity : t list option Atomic.t;
  }

  and base = {
    id : int;
    name : string;
    parent : base option;
    variants : t Modifier_map.t Atomic.t;
  }

  let next_base_id = Atomic.make 0
  let next_modifier_id = Atomic.make 0

  let define_base ?(name = "?") ?parent () =
    let base =
      {
        id = Atomic.fetch_and_add next_base_id 1;
        name;
        parent = Option.map (fun tag -> tag.base) parent;
        variants = Atomic.make Modifier_map.empty;
      }
    in
    let tag = { base; modifiers = []; specificity = Atomic.make None } in
    Atomic.set base.variants (Modifier_map.singleton [] tag);
    tag

  let define ?name ?parent () =
    match parent with
    | Some { modifiers = _ :: _; _ } -> Error `Modified_parent
    | _ -> Ok (define_base ?name ?parent ())

  let compare a b =
    let by_base = Int.compare a.base.id b.base.id in
    if by_base = 0 then List.compare compare_modifier a.modifiers b.modifiers
    else by_base

  let equal a b = compare a b = 0

  let rec intern base modifiers =
    let variants = Atomic.get base.variants in
    match Modifier_map.find_opt modifiers variants with
    | Some tag -> tag
    | None ->
        let tag = { base; modifiers; specificity = Atomic.make None } in
        let next = Modifier_map.add modifiers tag variants in
        if Atomic.compare_and_set base.variants variants next then tag
        else intern base modifiers

  let define_modifier ?name () =
    let modifier = { id = Atomic.fetch_and_add next_modifier_id 1; name } in
    let rec insert = function
      | [] -> [ modifier ]
      | head :: tail as modifiers ->
          let order = compare_modifier modifier head in
          if order = 0 then modifiers
          else if order < 0 then modifier :: modifiers
          else
            let next = insert tail in
            if next == tail then modifiers else head :: next
    in
    fun tag ->
      let modifiers = insert tag.modifiers in
      if modifiers == tag.modifiers then tag else intern tag.base modifiers

  let to_string tag =
    List.fold_left
      (fun text (modifier : modifier) ->
        match modifier.name with
        | Some name when name <> "" -> name ^ "(" ^ text ^ ")"
        | _ -> text)
      tag.base.name tag.modifiers

  let rec ancestry base =
    base
    :: (match base.parent with Some parent -> ancestry parent | None -> [])

  let power_set modifiers =
    List.fold_left
      (fun sets modifier ->
        sets @ List.map (fun subset -> subset @ [ modifier ]) sets)
      [ [] ] modifiers
    |> List.stable_sort (fun a b -> Int.compare (List.length b) (List.length a))

  let specificity tag =
    match Atomic.get tag.specificity with
    | Some result -> result
    | None ->
        let subsets = power_set tag.modifiers in
        let result =
          List.concat_map
            (fun base -> List.map (intern base) subsets)
            (ancestry tag.base)
        in
        Atomic.set tag.specificity (Some result);
        result
end

module Tags = struct
  let comment = Tag.define_base ~name:"comment" ()
  let line_comment = Tag.define_base ~name:"lineComment" ~parent:comment ()
  let block_comment = Tag.define_base ~name:"blockComment" ~parent:comment ()
  let doc_comment = Tag.define_base ~name:"docComment" ~parent:comment ()
  let name = Tag.define_base ~name:"name" ()
  let variable_name = Tag.define_base ~name:"variableName" ~parent:name ()
  let type_name = Tag.define_base ~name:"typeName" ~parent:name ()
  let tag_name = Tag.define_base ~name:"tagName" ~parent:type_name ()
  let property_name = Tag.define_base ~name:"propertyName" ~parent:name ()

  let attribute_name =
    Tag.define_base ~name:"attributeName" ~parent:property_name ()

  let class_name = Tag.define_base ~name:"className" ~parent:name ()
  let label_name = Tag.define_base ~name:"labelName" ~parent:name ()
  let namespace = Tag.define_base ~name:"namespace" ~parent:name ()
  let macro_name = Tag.define_base ~name:"macroName" ~parent:name ()
  let literal = Tag.define_base ~name:"literal" ()
  let string = Tag.define_base ~name:"string" ~parent:literal ()
  let doc_string = Tag.define_base ~name:"docString" ~parent:string ()
  let character = Tag.define_base ~name:"character" ~parent:string ()
  let attribute_value = Tag.define_base ~name:"attributeValue" ~parent:string ()
  let number = Tag.define_base ~name:"number" ~parent:literal ()
  let integer = Tag.define_base ~name:"integer" ~parent:number ()
  let float = Tag.define_base ~name:"float" ~parent:number ()
  let bool = Tag.define_base ~name:"bool" ~parent:literal ()
  let regexp = Tag.define_base ~name:"regexp" ~parent:literal ()
  let escape = Tag.define_base ~name:"escape" ~parent:literal ()
  let color = Tag.define_base ~name:"color" ~parent:literal ()
  let url = Tag.define_base ~name:"url" ~parent:literal ()
  let keyword = Tag.define_base ~name:"keyword" ()
  let self = Tag.define_base ~name:"self" ~parent:keyword ()
  let null = Tag.define_base ~name:"null" ~parent:keyword ()
  let atom = Tag.define_base ~name:"atom" ~parent:keyword ()
  let unit = Tag.define_base ~name:"unit" ~parent:keyword ()
  let modifier = Tag.define_base ~name:"modifier" ~parent:keyword ()

  let operator_keyword =
    Tag.define_base ~name:"operatorKeyword" ~parent:keyword ()

  let control_keyword =
    Tag.define_base ~name:"controlKeyword" ~parent:keyword ()

  let definition_keyword =
    Tag.define_base ~name:"definitionKeyword" ~parent:keyword ()

  let module_keyword = Tag.define_base ~name:"moduleKeyword" ~parent:keyword ()
  let operator = Tag.define_base ~name:"operator" ()
  let deref_operator = Tag.define_base ~name:"derefOperator" ~parent:operator ()

  let arithmetic_operator =
    Tag.define_base ~name:"arithmeticOperator" ~parent:operator ()

  let logic_operator = Tag.define_base ~name:"logicOperator" ~parent:operator ()

  let bitwise_operator =
    Tag.define_base ~name:"bitwiseOperator" ~parent:operator ()

  let compare_operator =
    Tag.define_base ~name:"compareOperator" ~parent:operator ()

  let update_operator =
    Tag.define_base ~name:"updateOperator" ~parent:operator ()

  let definition_operator =
    Tag.define_base ~name:"definitionOperator" ~parent:operator ()

  let type_operator = Tag.define_base ~name:"typeOperator" ~parent:operator ()

  let control_operator =
    Tag.define_base ~name:"controlOperator" ~parent:operator ()

  let punctuation = Tag.define_base ~name:"punctuation" ()
  let separator = Tag.define_base ~name:"separator" ~parent:punctuation ()
  let bracket = Tag.define_base ~name:"bracket" ~parent:punctuation ()
  let angle_bracket = Tag.define_base ~name:"angleBracket" ~parent:bracket ()
  let square_bracket = Tag.define_base ~name:"squareBracket" ~parent:bracket ()
  let paren = Tag.define_base ~name:"paren" ~parent:bracket ()
  let brace = Tag.define_base ~name:"brace" ~parent:bracket ()
  let content = Tag.define_base ~name:"content" ()
  let heading = Tag.define_base ~name:"heading" ~parent:content ()
  let heading1 = Tag.define_base ~name:"heading1" ~parent:heading ()
  let heading2 = Tag.define_base ~name:"heading2" ~parent:heading ()
  let heading3 = Tag.define_base ~name:"heading3" ~parent:heading ()
  let heading4 = Tag.define_base ~name:"heading4" ~parent:heading ()
  let heading5 = Tag.define_base ~name:"heading5" ~parent:heading ()
  let heading6 = Tag.define_base ~name:"heading6" ~parent:heading ()

  let content_separator =
    Tag.define_base ~name:"contentSeparator" ~parent:content ()

  let list = Tag.define_base ~name:"list" ~parent:content ()
  let quote = Tag.define_base ~name:"quote" ~parent:content ()
  let emphasis = Tag.define_base ~name:"emphasis" ~parent:content ()
  let strong = Tag.define_base ~name:"strong" ~parent:content ()
  let link = Tag.define_base ~name:"link" ~parent:content ()
  let monospace = Tag.define_base ~name:"monospace" ~parent:content ()
  let strikethrough = Tag.define_base ~name:"strikethrough" ~parent:content ()
  let inserted = Tag.define_base ~name:"inserted" ()
  let deleted = Tag.define_base ~name:"deleted" ()
  let changed = Tag.define_base ~name:"changed" ()
  let invalid = Tag.define_base ~name:"invalid" ()
  let meta = Tag.define_base ~name:"meta" ()
  let document_meta = Tag.define_base ~name:"documentMeta" ~parent:meta ()
  let annotation = Tag.define_base ~name:"annotation" ~parent:meta ()

  let processing_instruction =
    Tag.define_base ~name:"processingInstruction" ~parent:meta ()

  let definition = Tag.define_modifier ~name:"definition" ()
  let constant = Tag.define_modifier ~name:"constant" ()
  let function_ = Tag.define_modifier ~name:"function" ()
  let standard = Tag.define_modifier ~name:"standard" ()
  let local = Tag.define_modifier ~name:"local" ()
  let special = Tag.define_modifier ~name:"special" ()
end

module Base_map = Map.Make (Int)

type 'a candidate = {
  required : Tag.modifier list;
  style : 'a;
  matched : 'a option;
}

let compare_specificity (a, _) (b, _) =
  let size = Int.compare (List.length b) (List.length a) in
  if size <> 0 then size
  else
    (* Upstream enumerates the subsets like bit masks, with later-defined
       modifiers as the higher bits. Compare the latest difference first. *)
    List.compare Tag.compare_modifier (List.rev a) (List.rev b)

let rec subset required available =
  match (required, available) with
  | [], _ -> true
  | _, [] -> false
  | need :: rest, have :: tail ->
      let order = Tag.compare_modifier need have in
      if order = 0 then subset rest tail else order > 0 && subset required tail

let tag_highlighter ?all ?(usable = fun _ -> true) styles =
  let by_tag =
    List.fold_left
      (fun map (tags, style) ->
        List.fold_left
          (fun map (tag : Tag.t) ->
            Base_map.update tag.base.id
              (fun current ->
                let variants =
                  Option.value current ~default:Tag.Modifier_map.empty
                in
                Some (Tag.Modifier_map.add tag.modifiers style variants))
              map)
          map tags)
      Base_map.empty styles
    |> Base_map.bindings
    |> List.map (fun (id, variants) ->
        let candidates =
          Tag.Modifier_map.bindings variants
          |> List.sort compare_specificity
          |> List.map (fun (required, style) ->
              { required; style; matched = Some style })
        in
        (id, candidates))
    |> Array.of_list
  in
  let rec candidates_for id first last =
    if first > last then []
    else
      let middle = first + ((last - first) / 2) in
      let key, candidates = by_tag.(middle) in
      if id = key then candidates
      else if id < key then candidates_for id first (middle - 1)
      else candidates_for id (middle + 1) last
  in
  let last = Array.length by_tag - 1 in
  (* Only consider modifier sets actually registered for this base. Looking
     up a style doesn't need to build or retain the tag's full power set. *)
  let rec find_candidate modifiers = function
    | [] -> None
    | candidate :: candidates ->
        if subset candidate.required modifiers && usable candidate.style then
          candidate.matched
        else find_candidate modifiers candidates
  in
  let rec find modifiers (base : Tag.base) =
    let found = find_candidate modifiers (candidates_for base.id 0 last) in
    match (found, base.parent) with
    | None, Some parent -> find modifiers parent
    | _ -> found
  in
  let find_tag (tag : Tag.t) = find tag.modifiers tag.base in
  fun tags ->
    let matches = List.filter_map find_tag tags in
    match all with Some style -> style :: matches | None -> matches

let tag_class_highlighter ?all styles =
  let prefix = match all with Some "" -> None | _ -> all in
  let highlight =
    tag_highlighter ?all:prefix ~usable:(fun cls -> cls <> "") styles
  in
  fun tags ->
    match highlight tags with
    | [] -> all
    | classes -> Some (String.concat " " classes)

let class_highlighter =
  let open Tags in
  tag_class_highlighter
    [
      ([ link ], "tok-link");
      ([ heading ], "tok-heading");
      ([ emphasis ], "tok-emphasis");
      ([ strong ], "tok-strong");
      ([ keyword ], "tok-keyword");
      ([ atom ], "tok-atom");
      ([ bool ], "tok-bool");
      ([ url ], "tok-url");
      ([ label_name ], "tok-labelName");
      ([ inserted ], "tok-inserted");
      ([ deleted ], "tok-deleted");
      ([ literal ], "tok-literal");
      ([ string ], "tok-string");
      ([ number ], "tok-number");
      ([ regexp; escape; special string ], "tok-string2");
      ([ variable_name ], "tok-variableName");
      ([ local variable_name ], "tok-variableName tok-local");
      ([ definition variable_name ], "tok-variableName tok-definition");
      ([ special variable_name ], "tok-variableName2");
      ([ definition property_name ], "tok-propertyName tok-definition");
      ([ type_name ], "tok-typeName");
      ([ namespace ], "tok-namespace");
      ([ class_name ], "tok-className");
      ([ macro_name ], "tok-macroName");
      ([ property_name ], "tok-propertyName");
      ([ operator ], "tok-operator");
      ([ comment ], "tok-comment");
      ([ meta ], "tok-meta");
      ([ invalid ], "tok-invalid");
      ([ punctuation ], "tok-punctuation");
    ]
