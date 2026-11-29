(* Ported from @lezer/highlight src/highlight.ts at
   411321ba47cffc8845e79e1a3c773e0bcaf8b5b5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT license. *)

type t = {
  (* A live variant also keeps its canonical prefix alive. *)
  origin : (t * t) option;
  id : int;
  name : string;
  parent : t option;
  modifiers : modifier list;
  specificity : t list option Atomic.t;
}

and modifier = {
  modifier_id : int;
  modifier_name : string option;
  variants : (t, t) Weak_identity_map.t;
  busy : bool Atomic.t;
}

let compare_modifier a b = Int.compare a.modifier_id b.modifier_id
let next_tag_id = Atomic.make 0
let next_modifier_id = Atomic.make 0

let rec allocate_id counter =
  let id = Atomic.get counter in
  if id = max_int then failwith "Lezer Highlight identity space exhausted";
  if Atomic.compare_and_set counter id (id + 1) then id else allocate_id counter

let define_base ?(name = "?") ?parent () =
  {
    origin = None;
    id = allocate_id next_tag_id;
    name;
    parent;
    modifiers = [];
    specificity = Atomic.make None;
  }

let define ?name ?parent () =
  match parent with
  | Some { modifiers = _ :: _; _ } -> Error `Modified_parent
  | _ -> Ok (define_base ?name ?parent ())

let unmodified tag =
  match tag.origin with None -> tag | Some (base, _) -> base

let compare a b =
  let by_base = Int.compare (unmodified a).id (unmodified b).id in
  if by_base = 0 then List.compare compare_modifier a.modifiers b.modifiers
  else by_base

let equal (a : t) b = a == b

(* Each sorted extension is keyed weakly by its preceding variant. Once an
   entire combination is unused, a live base or a live subset of modifiers
   cannot keep a discarded modifier and all its combinations alive. *)
let extend base previous modifier reversed full =
  while not (Atomic.compare_and_set modifier.busy false true) do
    ()
  done;
  Fun.protect
    ~finally:(fun () -> Atomic.set modifier.busy false)
    (fun () ->
      match Weak_identity_map.get modifier.variants previous with
      | Some tag -> tag
      | None ->
          let modifiers =
            match full with
            | Some modifiers -> modifiers
            | None -> List.rev reversed
          in
          let tag =
            {
              base with
              origin = Some (base, previous);
              id = allocate_id next_tag_id;
              modifiers;
              specificity = Atomic.make None;
            }
          in
          Weak_identity_map.set modifier.variants previous tag;
          tag)

let intern base modifiers =
  let rec loop previous reversed = function
    | [] -> previous
    | modifier :: rest ->
        let reversed = modifier :: reversed in
        let full = if rest = [] then Some modifiers else None in
        loop (extend base previous modifier reversed full) reversed rest
  in
  loop base [] modifiers

let define_modifier ?name () =
  let modifier =
    {
      modifier_id = allocate_id next_modifier_id;
      modifier_name = name;
      variants = Weak_identity_map.create ~hash:(fun (tag : t) -> tag.id) ();
      busy = Atomic.make false;
    }
  in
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
    if modifiers == tag.modifiers then tag
    else intern (unmodified tag) modifiers

let to_string tag =
  let rec prepare openings count = function
    | [] ->
        if count = 0 then tag.name
        else String.concat "" (openings @ [ tag.name; String.make count ')' ])
    | { modifier_name = Some name; _ } :: rest when name <> "" ->
        prepare (name :: "(" :: openings) (count + 1) rest
    | _ :: rest -> prepare openings count rest
  in
  prepare [] 0 tag.modifiers

let rec ancestry base =
  base :: (match base.parent with Some parent -> ancestry parent | None -> [])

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
          (ancestry (unmodified tag))
      in
      Atomic.set tag.specificity (Some result);
      result

module Base_map = Map.Make (Int)

module Binding_map = Map.Make (struct
  type t = modifier list

  let compare = List.compare compare_modifier
end)

type 'a candidate = {
  required : modifier list;
  style : 'a;
  matched : 'a option;
}

let compare_specificity (a, _) (b, _) =
  let size = Int.compare (List.length b) (List.length a) in
  if size <> 0 then size
  else
    (* Upstream enumerates the subsets like bit masks, with later-defined
       modifiers as the higher bits. Compare the latest difference first. *)
    List.compare compare_modifier (List.rev a) (List.rev b)

let rec subset required available =
  match (required, available) with
  | [], _ -> true
  | _, [] -> false
  | need :: rest, have :: tail ->
      let order = compare_modifier need have in
      if order = 0 then subset rest tail else order > 0 && subset required tail

let compile_first_match ?(usable = fun _ -> true) styles =
  let by_tag =
    List.fold_left
      (fun map (tags, style) ->
        List.fold_left
          (fun map (tag : t) ->
            Base_map.update (unmodified tag).id
              (fun current ->
                let variants =
                  Option.value current ~default:Binding_map.empty
                in
                Some (Binding_map.add tag.modifiers style variants))
              map)
          map tags)
      Base_map.empty styles
    |> Base_map.bindings
    |> List.map (fun (id, variants) ->
        let candidates =
          Binding_map.bindings variants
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
  let rec find modifiers (base : t) =
    let found = find_candidate modifiers (candidates_for base.id 0 last) in
    match (found, base.parent) with
    | None, Some parent -> find modifiers parent
    | _ -> found
  in
  fun tag -> find tag.modifiers (unmodified tag)
