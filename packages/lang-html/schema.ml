(* Port of CodeMirror lang-html src/complete.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

module Text = Codemirror_ml_state.Utf16

type text = Text.t
type attribute_spec = Free_form | Values of text list

type tag_spec = {
  attrs : (text * attribute_spec) list;
  global_attrs : bool;
  children : text list option;
}

let tag_spec ?(attrs = []) ?(global_attrs = true) ?children () =
  { attrs; global_attrs; children }

module Key = struct
  type t = text

  let compare left right =
    let length = Text.length left in
    let rec loop i =
      if i = length then 0
      else
        let cmp = Int.compare (Text.get left i) (Text.get right i) in
        if cmp = 0 then loop (i + 1) else cmp
    in
    let cmp = Int.compare length (Text.length right) in
    if cmp = 0 then loop 0 else cmp
end

module Names = Set.Make (Key)
module Map = Map.Make (Key)

type 'a entries = { names : text list; by_name : 'a Map.t }

(* JavaScript enumerates array-index keys before keys in insertion order. *)
let array_index key =
  let length = Text.length key in
  let rec scan pos index =
    if pos = length then
      if Int64.compare index 4_294_967_295L < 0 then Some index else None
    else
      let digit = Text.get key pos - Char.code '0' in
      if digit < 0 || digit > 9 then None
      else scan (pos + 1) Int64.(add (mul index 10L) (of_int digit))
  in
  if length = 0 || length > 10 || (length > 1 && Text.get key 0 = Char.code '0')
  then None
  else scan 0 0L

let entries values =
  let by_name, keys =
    List.fold_left
      (fun (by_name, keys) (key, value) ->
        let keys =
          if Map.mem key by_name then keys else (key, array_index key) :: keys
        in
        (Map.add key value by_name, keys))
      (Map.empty, []) values
  in
  let compare (_, left) (_, right) =
    match (left, right) with
    | Some left, Some right -> Int64.compare left right
    | Some _, None -> -1
    | None, Some _ -> 1
    | None, None -> 0
  in
  let names = List.stable_sort compare (List.rev keys) |> List.map fst in
  { names; by_name }

let lookup entries name = Map.find_opt name entries.by_name

type tag = {
  attrs : attribute_spec entries;
  global_attrs : bool;
  children : text list option;
}

type t = { tags : tag entries; global_attrs : attribute_spec entries }

let names = List.map Text.of_utf8

let attrs =
  List.map (fun (key, values) ->
      ( Text.of_utf8 key,
        match values with
        | None -> Free_form
        | Some values -> Values (names values) ))

let compile_tag (name, (spec : tag_spec)) =
  ( name,
    {
      attrs = entries spec.attrs;
      global_attrs = spec.global_attrs;
      children = spec.children;
    } )

let default_tags =
  List.map
    (fun (key, (tag : Schema_data.tag)) ->
      compile_tag
        ( Text.of_utf8 key,
          tag_spec ~attrs:(attrs tag.attrs)
            ?children:(Option.map names tag.children)
            () ))
    Schema_data.tags

let global_attrs = attrs Schema_data.global_attrs

let default =
  { tags = entries default_tags; global_attrs = entries global_attrs }

let create ?(extra_tags = []) ?(extra_global_attributes = []) () =
  {
    tags = entries (default_tags @ List.map compile_tag extra_tags);
    global_attrs = entries (global_attrs @ extra_global_attributes);
  }

let allowed_children schema tag =
  match lookup schema.tags tag with
  | Some { children = Some children; _ } -> children
  | _ -> schema.tags.names

let attribute_names schema tag =
  match lookup schema.tags tag with
  | Some { attrs; global_attrs = false; _ } -> attrs.names
  | Some { attrs; _ } -> attrs.names @ schema.global_attrs.names
  | None -> schema.global_attrs.names

let attribute_values schema ~tag name =
  match lookup schema.global_attrs name with
  | Some (Values values) -> Some values
  | None | Some Free_form -> (
      match
        Option.bind (lookup schema.tags tag) (fun tag -> lookup tag.attrs name)
      with
      | Some (Values values) -> Some values
      | None | Some Free_form -> None)
