(* Adapted from @codemirror/state 6.7.6, commit 651084c8a322b3a19b2bb3e00eee7d4a61d641af.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

module Int_map = Map.Make (Int)

type 'a annotation_type = 'a Typed_key.t
type annotation = Annotation : 'a annotation_type * 'a -> annotation

type 'a effect_type = {
  effect_key : 'a Typed_key.t;
  mapper : 'a -> Change_desc.t -> 'a option;
}

type state_effect = Effect : 'a effect_type * 'a -> state_effect
type compartment = unit Typed_key.t

type editor_state = {
  config : configuration;
  doc : Text.t;
  selection : Editor_selection.t;
  clock : unit -> float;
  statuses : (int, status) Hashtbl.t;
  mutable phase : phase;
}

and transaction = {
  start_state : editor_state;
  changes : Change_set.t;
  explicit_selection : Editor_selection.t option;
  effects : state_effect list;
  annotations : annotation list;
  scroll_into_view : bool;
  mutable cached_doc : Text.t option;
  mutable cached_state : editor_state option;
}

and transaction_spec = {
  spec_changes : Change_set.spec option;
  spec_selection : Editor_selection.t option;
  spec_effects : state_effect list;
  spec_annotations : annotation list;
  spec_scroll_into_view : bool;
  spec_filter : bool;
  spec_sequential : bool;
}

and extension = { extension_id : int; node : extension_node }

and extension_node =
  | Group of extension list
  | Precedence of int * extension
  | Compartment of compartment * extension
  | Field_node : 'a field -> extension_node
  | Provider_node : ('i, 'o) facet * 'i provider -> extension_node
  | Initializer_node of initializer_provider

and initializer_provider =
  | Initializer : 'a field * (editor_state -> 'a) -> initializer_provider

and ('i, 'o) facet = {
  reader : 'o reader;
  input_key : 'i Typed_key.t;
  combine : 'i list -> 'o;
  compare_input : 'i -> 'i -> bool;
  compare_output : 'o -> 'o -> bool;
  static : bool;
  mutable enables : extension option;
}

and 'o reader = { output_key : 'o Typed_key.t; default : 'o }

and 'a field = {
  field_key : 'a Typed_key.t;
  create : editor_state -> 'a;
  update : 'a -> transaction -> 'a;
  compare_field : 'a -> 'a -> bool;
  mutable provide : extension option;
  to_json : ('a -> editor_state -> Json.t) option;
  from_json : (Json.t -> editor_state -> 'a) option;
}

and 'i provider = {
  provider_key : 'i list Typed_key.t;
  source : 'i source;
}

and 'i source =
  | Static of 'i
  | Single of dependency list * (editor_state -> 'i)
  | Multi of dependency list * (editor_state -> 'i list)

and dependency =
  | Doc
  | Selection
  | Read_facet : 'o reader -> dependency
  | Read_field : 'a field -> dependency

and configuration = {
  base : extension;
  compartments : extension Int_map.t;
  slots : packed_slot Int_map.t;
  dynamics : packed_slot list;
  facet_providers : int list Int_map.t;
  initializers : extension Int_map.t;
}

and packed_slot = Slot : 'a Typed_key.t * 'a slot -> packed_slot

and 'a slot =
  | Constant of 'a
  | Dynamic of (editor_state -> phase -> 'a * bool)

and phase =
  | Create
  | Reconfigure of editor_state
  | Update of editor_state * transaction
  | Complete

and status =
  | Computing
  | Computed : 'a Typed_key.t * 'a * bool -> status

let rec same_list equal a b =
  a == b ||
  match a, b with
  | x :: xs, y :: ys -> equal x y && same_list equal xs ys
  | _ -> false

module Annotation = struct
  type 'a key = 'a annotation_type
  type t = annotation

  let define = Typed_key.create
  let of_ key value = Annotation (key, value)

  let get (type a) (key : a key) (Annotation (other, value)) : a option =
    match Typed_key.equal key other with
    | Some Typed_key.Refl -> Some value
    | None -> None

  let is key annotation = Option.is_some (get key annotation)
end

module State_effect = struct
  type 'a key = 'a effect_type
  type t = state_effect

  let define ?(map = fun value _ -> Some value) () =
    { effect_key = Typed_key.create (); mapper = map }

  let of_ key value = Effect (key, value)

  let get (type a) (key : a key) (Effect (other, value)) : a option =
    match Typed_key.equal key.effect_key other.effect_key with
    | Some Typed_key.Refl -> Some value
    | None -> None

  let is key state_effect = Option.is_some (get key state_effect)

  let map (Effect (key, value) as state_effect) changes =
    match key.mapper value changes with
    | None -> None
    | Some mapped when mapped == value -> Some state_effect
    | Some mapped -> Some (of_ key mapped)

  let map_effects effects changes =
    List.filter_map (fun state_effect -> map state_effect changes) effects

  let reconfigure : extension key = define ()
  let append_config : extension key = define ()
end

let compartment_effect : (compartment * extension) State_effect.key =
  State_effect.define ()

let new_extension node =
  { extension_id = Typed_key.id (Typed_key.create ()); node }

module Extension = struct
  type t = extension

  let group extensions = new_extension (Group extensions)
  let empty = group []
  let equal a b = a.extension_id = b.extension_id
end

module Precedence = struct
  let wrap level extension = new_extension (Precedence (level, extension))
  let highest = wrap 0
  let high = wrap 1
  let default = wrap 2
  let low = wrap 3
  let lowest = wrap 4
end

module Compartment = struct
  type t = compartment

  let create = Typed_key.create
  let of_ compartment extension = new_extension (Compartment (compartment, extension))
  let reconfigure compartment extension =
    State_effect.of_ compartment_effect (compartment, extension)
  let get compartment state =
    Int_map.find_opt (Typed_key.id compartment) state.config.compartments
end

module State_field = struct
  type 'a t = 'a field
  type packed = Field : 'a t -> packed

  let define ~create ~update ?(compare = ( == )) ?provide ?to_json ?from_json () =
    let field = {
      field_key = Typed_key.create (); create; update; compare_field = compare;
      provide = None; to_json; from_json;
    } in
    field.provide <- Option.map (fun f -> f field) provide;
    field

  let extension field =
    { extension_id = Typed_key.id field.field_key; node = Field_node field }

  let init field create =
    Extension.group [
      extension field;
      new_extension (Initializer_node (Initializer (field, create)));
    ]

  let dependency field = Read_field field
end

let invariant () = failwith "Invalid editor state slot"

let find_slot (type a) state (key : a Typed_key.t) : a slot option =
  match Int_map.find_opt (Typed_key.id key) state.config.slots with
  | None -> None
  | Some (Slot (stored, slot)) ->
    match Typed_key.equal key stored with
    | Some Typed_key.Refl -> Some slot
    | None -> invariant ()

let ensure (type a) state (key : a Typed_key.t) (slot : a slot) : a * bool =
  match slot with
  | Constant value -> value, false
  | Dynamic compute ->
    let id = Typed_key.id key in
    match Hashtbl.find_opt state.statuses id with
    | Some Computing -> failwith "Cyclic dependency between fields and/or facets"
    | Some (Computed (stored, value, changed)) ->
      (match Typed_key.equal key stored with
       | Some Typed_key.Refl -> value, changed
       | None -> invariant ())
    | None ->
      Hashtbl.add state.statuses id Computing;
      match compute state state.phase with
      | value, changed ->
        Hashtbl.replace state.statuses id (Computed (key, value, changed));
        value, changed
      | exception error ->
        Hashtbl.remove state.statuses id;
        raise error

let lookup state key =
  Option.map (fun slot -> fst (ensure state key slot)) (find_slot state key)

let lookup_present state key =
  match lookup state key with
  | Some value -> value
  | None -> invariant ()

let changed state key =
  match find_slot state key with
  | None -> false
  | Some slot -> snd (ensure state key slot)

let read_facet state reader =
  match lookup state reader.output_key with
  | Some value -> value
  | None -> reader.default

let facet state facet = read_facet state facet.reader

let field_opt state field = lookup state field.field_key

let field state key =
  match field_opt state key with
  | Some value -> value
  | None -> invalid_arg "Field is not present in this state"

module Facet = struct
  type ('i, 'o) t = ('i, 'o) facet
  type nonrec 'o reader = 'o reader
  type dep = dependency

  let define ~combine ?(compare_input = ( == )) ?(compare = ( == )) ?(static = false)
      ?enables () =
    let facet = {
      reader = { output_key = Typed_key.create (); default = combine [] };
      input_key = Typed_key.create (); combine; compare_input; compare_output = compare;
      static; enables = None;
    } in
    facet.enables <- Option.map (fun f -> f facet) enables;
    facet

  let define_list ?(compare_input = ( == )) ?(compare = same_list ( == )) ?static
      ?enables () =
    define ~combine:Fun.id ~compare_input ~compare ?static ?enables ()

  let reader facet = facet.reader
  let dependency facet = Read_facet facet.reader
  let reader_dependency reader = Read_facet reader
  let doc = Doc
  let selection = Selection

  let provider facet source =
    let provider_key = Typed_key.create () in
    { extension_id = Typed_key.id provider_key; node = Provider_node (facet, { provider_key; source }) }

  let of_ facet value = provider facet (Static value)

  let dynamic facet source =
    if facet.static then invalid_arg "Can't compute a static facet";
    provider facet source

  let compute facet deps f = dynamic facet (Single (deps, f))
  let compute_n facet deps f = dynamic facet (Multi (deps, f))

  let from_map facet key f =
    compute facet [Read_field key] (fun state -> f (field state key))

  let from facet field = from_map facet field Fun.id
end

let flatten base compartments =
  let buckets = Array.make 5 [] in
  let seen = Hashtbl.create 16 in
  let new_compartments = ref Int_map.empty in
  let rec visit level extension =
    let id = extension.extension_id in
    match Hashtbl.find_opt seen id with
    | Some previous when previous <= level -> ()
    | previous ->
      Hashtbl.replace seen id level;
      Option.iter (fun _ ->
          match extension.node with
          | Compartment (compartment, _) ->
            new_compartments := Int_map.remove (Typed_key.id compartment) !new_compartments
          | _ -> ()) previous;
      let add () = buckets.(level) <- extension :: buckets.(level) in
      match extension.node with
      | Group children -> List.iter (visit level) children
      | Precedence (desired, child) -> visit desired child
      | Compartment (compartment, default) ->
        let key = Typed_key.id compartment in
        if Int_map.mem key !new_compartments then
          invalid_arg "Duplicate use of compartment in extensions";
        let content = Option.value ~default (Int_map.find_opt key compartments) in
        new_compartments := Int_map.add key content !new_compartments;
        visit level content
      | Field_node field ->
        add ();
        Option.iter (visit level) field.provide
      | Provider_node (facet, _) ->
        add ();
        Option.iter (visit 2) facet.enables
      | Initializer_node _ -> add ()
  in
  visit 2 base;
  (* A provider may be promoted to a higher precedence later in traversal.
     Skip superseded entries in one pass, preserving their final insertion order. *)
  let flat = ref [] in
  for level = Array.length buckets - 1 downto 0 do
    List.iter
      (fun extension ->
        if Hashtbl.find seen extension.extension_id = level then
          flat := extension :: !flat)
      buckets.(level)
  done;
  !flat,
  !new_compartments

let find_initializer (type a) config (field : a field) :
    (extension * (editor_state -> a)) option =
  match Int_map.find_opt (Typed_key.id field.field_key) config.initializers with
  | Some ({ node = Initializer_node (Initializer (target, create)); _ } as extension) ->
    (match Typed_key.equal field.field_key target.field_key with
     | Some Typed_key.Refl -> Some (extension, create)
     | None -> invariant ())
  | Some _ -> invariant ()
  | None -> None

let field_slot field =
  let initialize state =
    match find_initializer state.config field with
    | Some (_, create) -> create state
    | None -> field.create state
  in
  let compute state = function
    | Create -> initialize state, true
    | Reconfigure old ->
      let fresh_initializer =
        match find_initializer state.config field with
        | None -> false
        | Some (extension, _) ->
          match find_initializer old.config field with
          | None -> true
          | Some (old_extension, _) -> not (Extension.equal extension old_extension)
      in
      if fresh_initializer then initialize state, true
      else
        (match field_opt old field with
         | Some value -> value, false
         | None -> initialize state, true)
    | Update (start, tr) ->
      let old = lookup_present start field.field_key in
      let next = field.update old tr in
      if field.compare_field old next then old, false else next, true
    | Complete -> invariant ()
  in
  Slot (field.field_key, Dynamic compute)

let doc_changed tr = not (Change_set.is_empty tr.changes)

let dependency_changed state = function
  | Doc | Selection -> false
  | Read_facet reader -> changed state reader.output_key
  | Read_field field -> changed state field.field_key

let dependency_same old state = function
  | Doc | Selection -> true
  | Read_facet reader -> read_facet old reader == read_facet state reader
  | Read_field field ->
    match field_opt old field, field_opt state field with
    | None, None -> true
    | Some a, Some b -> a == b
    | _ -> false

(* Ensure every declared slot in dependency order, even after a change. *)
let any_changed f elements =
  List.fold_left (fun previous element -> f element || previous) false elements

let provider_slot compare provider =
  let key = provider.provider_key in
  let dynamic deps get same =
    let doc = List.exists (function Doc -> true | _ -> false) deps in
    let selection = List.exists (function Selection -> true | _ -> false) deps in
    let recompute state old =
      let value = get state in
      if same value old then old, false else value, true
    in
    Dynamic (fun state -> function
      | Create -> get state, true
      | Reconfigure old ->
        (match lookup old key with
         | None -> get state, true
         | Some value ->
           if List.for_all (dependency_same old state) deps then value, false
           else recompute state value)
      | Update (start, tr) ->
        let value = lookup_present start key in
        if (doc && doc_changed tr)
           || (selection && (doc_changed tr || Option.is_some tr.explicit_selection))
           || any_changed (dependency_changed state) deps
        then recompute state value
        else value, false
      | Complete -> invariant ())
  in
  let slot =
    match provider.source with
    | Static value -> Constant [value]
    | Single (deps, get) ->
      dynamic deps (fun state -> [get state]) (same_list compare)
    | Multi (deps, get) -> dynamic deps get (same_list compare)
  in
  Slot (key, slot)

let dynamic_facet_slot facet providers ids =
  let key = facet.reader.output_key in
  let get state =
    facet.combine (List.concat_map (fun p -> lookup_present state p.provider_key) providers)
  in
  let provider_changed state p = changed state p.provider_key in
  let compute state = function
    | Create -> get state, true
    | Reconfigure old ->
      let dep_changed = any_changed (provider_changed state) providers in
      let old_value = read_facet old facet.reader in
      let same_providers =
        match Int_map.find_opt (Typed_key.id key) old.config.facet_providers with
        | Some old_ids -> same_list Int.equal ids old_ids
        | None -> false
      in
      if not dep_changed && same_providers then old_value, false
      else
        let value = get state in
        if facet.compare_output value old_value then old_value, false else value, true
    | Update (start, _) ->
      let old_value = lookup_present start key in
      if not (any_changed (provider_changed state) providers) then old_value, false
      else
        let value = get state in
        if facet.compare_output value old_value then old_value, false else value, true
    | Complete -> invariant ()
  in
  Slot (key, Dynamic compute)

type provider_group =
  | Providers : ('i, 'o) facet * 'i provider list -> provider_group

let add_provider (type i o) groups (facet : (i, o) facet) (provider : i provider) =
  let id = Typed_key.id facet.reader.output_key in
  let group =
    match Int_map.find_opt id groups with
    | None -> Providers (facet, [provider])
    | Some (Providers (other, providers)) ->
      match Typed_key.equal facet.input_key other.input_key with
      | Some Typed_key.Refl -> Providers (facet, provider :: providers)
      | None -> invariant ()
  in
  Int_map.add id group groups

let resolve_config base compartments old =
  let flat, compartments = flatten base compartments in
  let slots = ref Int_map.empty and dynamics = ref [] in
  let add (Slot (key, slot) as packed) =
    slots := Int_map.add (Typed_key.id key) packed !slots;
    match slot with
    | Constant _ -> ()
    | Dynamic _ -> dynamics := packed :: !dynamics
  in
  let groups, initializers =
    List.fold_left (fun (groups, initializers) extension ->
        match extension.node with
        | Field_node field ->
          add (field_slot field);
          groups, initializers
        | Provider_node (facet, provider) ->
          add_provider groups facet provider, initializers
        | Initializer_node (Initializer (field, _)) ->
          let id = Typed_key.id field.field_key in
          let initializers =
            if Int_map.mem id initializers then initializers
            else Int_map.add id extension initializers
          in
          groups, initializers
        | _ -> invariant ()) (Int_map.empty, Int_map.empty) flat
  in
  let facet_providers = Int_map.mapi (fun id (Providers (facet, reversed)) ->
      let providers = List.rev reversed in
      let ids = List.map (fun p -> Typed_key.id p.provider_key) providers in
      let static = List.filter_map (fun p ->
          match p.source with Static value -> Some value | _ -> None) providers
      in
      if List.length static = List.length providers then begin
        let value =
          match old with
          | None -> facet.combine static
          | Some old ->
            let old_value = read_facet old facet.reader in
            (match Int_map.find_opt id old.config.facet_providers with
             | Some previous when same_list Int.equal previous ids -> old_value
             | _ ->
               let value = facet.combine static in
               if facet.compare_output value old_value then old_value else value)
        in
        add (Slot (facet.reader.output_key, Constant value))
      end else begin
        List.iter (fun provider -> add (provider_slot facet.compare_input provider)) providers;
        add (dynamic_facet_slot facet providers ids)
      end;
      ids) groups
  in
  { base; compartments; slots = !slots; dynamics = List.rev !dynamics; facet_providers; initializers }

let build_state ?tr config doc selection clock phase =
  let state = {
    config; doc; selection; clock; phase;
    statuses = Hashtbl.create (List.length config.dynamics);
  } in
  Option.iter (fun tr -> tr.cached_state <- Some state) tr;
  match List.iter (fun (Slot (key, slot)) -> ignore (ensure state key slot)) config.dynamics with
  | () ->
    state.phase <- Complete;
    state
  | exception error ->
    state.phase <- Complete;
    Option.iter (fun tr -> tr.cached_state <- None) tr;
    raise error

let time : float Annotation.key = Annotation.define ()
let user_event : string Annotation.key = Annotation.define ()
let add_to_history : bool Annotation.key = Annotation.define ()
let remote : bool Annotation.key = Annotation.define ()

let first_or default = function first :: _ -> first | [] -> default

let allow_multiple_selections =
  Facet.define ~combine:(List.exists Fun.id) ~static:true ()

let same_separator a b =
  match a, b with
  | None, None -> true
  | Some a, Some b -> Utf16.equal a b
  | _ -> false

let line_separator =
  Facet.define ~combine:(function head :: _ -> Some head | [] -> None) ~compare:same_separator
    ~compare_input:Utf16.equal ~static:true ()

let tab_size_facet = Facet.define ~combine:(first_or 4) ()
let read_only_facet = Facet.define ~combine:(first_or false) ()

type change_filter_result = Allow | Cancel | Protect of (int * int) list
type transaction_filter_result = Transaction of transaction | Specs of transaction_spec list
type transaction_extension = {
  added_effects : state_effect list;
  added_annotations : annotation list;
}

let change_filter : (transaction -> change_filter_result, _) facet = Facet.define_list ()
let transaction_filter : (transaction -> transaction_filter_result, _) facet = Facet.define_list ()
let transaction_extender : (transaction -> transaction_extension option, _) facet =
  Facet.define_list ()

let transaction_annotation tr key =
  List.find_map (Annotation.get key) tr.annotations

let new_transaction start_state changes explicit_selection effects annotations scroll_into_view =
  Option.iter (Editor_selection.check ~doc_length:(Change_set.new_length changes)) explicit_selection;
  let annotations =
    if List.exists (Annotation.is time) annotations then annotations
    else annotations @ [Annotation.of_ time (start_state.clock ())]
  in
  {
    start_state; changes; explicit_selection; effects; annotations; scroll_into_view;
    cached_doc = None; cached_state = None;
  }

let new_doc tr =
  match tr.cached_doc with
  | Some document -> document
  | None ->
    let document = Change_set.apply tr.changes tr.start_state.doc in
    tr.cached_doc <- Some document;
    document

let new_selection tr =
  match tr.explicit_selection with
  | Some selection -> selection
  | None -> Editor_selection.map tr.start_state.selection (Change_set.desc tr.changes)

let apply_transaction tr =
  let start = tr.start_state in
  let base, compartments, reconfigured =
    List.fold_left (fun (base, compartments, changed) state_effect ->
        match State_effect.get compartment_effect state_effect with
        | Some (compartment, extension) ->
          base, Int_map.add (Typed_key.id compartment) extension compartments, true
        | None ->
          match State_effect.get State_effect.reconfigure state_effect with
          | Some base -> base, compartments, true
          | None ->
            match State_effect.get State_effect.append_config state_effect with
            | Some extension -> Extension.group [base; extension], compartments, true
            | None -> base, compartments, changed)
      (start.config.base, start.config.compartments, false) tr.effects
  in
  let initial =
    if reconfigured then
      let config = resolve_config base compartments (Some start) in
      build_state config start.doc start.selection start.clock (Reconfigure start)
    else start
  in
  let selection = new_selection tr in
  let selection =
    if facet start allow_multiple_selections then selection
    else Editor_selection.as_single selection
  in
  build_state ~tr initial.config (new_doc tr) selection start.clock (Update (initial, tr))

let transaction_state tr =
  match tr.cached_state with
  | Some state -> state
  | None -> apply_transaction tr

let is_user_event tr event =
  match transaction_annotation tr user_event with
  | None | Some "" -> false
  | Some actual ->
    let length = String.length event in
    String.equal actual event ||
    (String.length actual > length && actual.[length] = '.' &&
     String.starts_with ~prefix:event actual)

module Transaction = struct
  type t = transaction
  type spec = transaction_spec

  let spec ?changes ?selection ?(effects = []) ?(annotations = []) ?user_event:event
      ?(scroll_into_view = false) ?(filter = true) ?(sequential = false) () =
    let annotations =
      match event with
      | None | Some "" -> annotations
      | Some event -> annotations @ [Annotation.of_ user_event event]
    in
    {
      spec_changes = changes; spec_selection = selection; spec_effects = effects;
      spec_annotations = annotations; spec_scroll_into_view = scroll_into_view;
      spec_filter = filter; spec_sequential = sequential;
    }

  let as_spec tr =
    spec ~changes:(Change_set.Set tr.changes) ?selection:tr.explicit_selection
      ~effects:tr.effects ~annotations:tr.annotations ~scroll_into_view:tr.scroll_into_view ()

  let start_state tr = tr.start_state
  let changes tr = tr.changes
  let selection tr = tr.explicit_selection
  let effects tr = tr.effects
  let annotations tr = tr.annotations
  let scroll_into_view tr = tr.scroll_into_view
  let new_doc = new_doc
  let new_selection = new_selection
  let state = transaction_state
  let annotation = transaction_annotation
  let doc_changed = doc_changed
  let reconfigured tr = tr.start_state.config != (state tr).config
  let is_user_event = is_user_event
  let time = time
  let user_event = user_event
  let add_to_history = add_to_history
  let remote = remote
end

let split_separator state =
  match facet state line_separator with
  | Some separator when Utf16.length separator > 0 -> Some separator
  | _ -> None

let resolve_changes state length = function
  | None -> Change_set.empty length
  | Some (Change_set.Set set) -> set
  | Some spec -> Change_set.of_spec ?line_separator:(split_separator state) ~length spec

type resolved_spec = {
  resolved_changes : Change_set.t;
  resolved_selection : Editor_selection.t option;
  resolved_effects : state_effect list;
  resolved_annotations : annotation list;
  resolved_scroll : bool;
}

let resolve_spec state length spec =
  {
    resolved_changes = resolve_changes state length spec.spec_changes;
    resolved_selection = spec.spec_selection;
    resolved_effects = spec.spec_effects;
    resolved_annotations = spec.spec_annotations;
    resolved_scroll = spec.spec_scroll_into_view;
  }

let resolve_existing tr =
  {
    resolved_changes = tr.changes; resolved_selection = tr.explicit_selection;
    resolved_effects = tr.effects; resolved_annotations = tr.annotations;
    resolved_scroll = tr.scroll_into_view;
  }

let merge_specs a b sequential =
  let a_changes = a.resolved_changes and b_changes = b.resolved_changes in
  let map_a, map_b, changes =
    if sequential then
      Change_set.desc b_changes, Change_set.desc (Change_set.empty (Change_set.length b_changes)),
      Change_set.compose a_changes b_changes
    else
      let b_mapped = Change_set.map b_changes (Change_set.desc a_changes) in
      Change_set.desc b_mapped, Change_set.map_desc a_changes ~before:true (Change_set.desc b_changes),
      Change_set.compose a_changes b_mapped
  in
  let selection =
    match b.resolved_selection with
    | Some selection -> Some (Editor_selection.map selection map_b)
    | None -> Option.map (fun selection -> Editor_selection.map selection map_a) a.resolved_selection
  in
  {
    resolved_changes = changes; resolved_selection = selection;
    resolved_effects =
      State_effect.map_effects a.resolved_effects map_a @ State_effect.map_effects b.resolved_effects map_b;
    resolved_annotations = a.resolved_annotations @ b.resolved_annotations;
    resolved_scroll = a.resolved_scroll || b.resolved_scroll;
  }

let create_resolved state spec =
  new_transaction state spec.resolved_changes spec.resolved_selection spec.resolved_effects
    spec.resolved_annotations spec.resolved_scroll

let join_ranges a b =
  let rec join acc a b =
    let add acc (from, to_) =
      match acc with
      | (last_from, last_to) :: rest when last_to >= from ->
        (last_from, max last_to to_) :: rest
      | _ -> (from, to_) :: acc
    in
    match a, b with
    | [], [] -> List.rev acc
    | ((from_a, _) as range) :: rest, (from_b, _) :: _ when from_a <= from_b ->
      join (add acc range) rest b
    | _, range :: rest -> join (add acc range) a rest
    | range :: rest, [] -> join (add acc range) rest []
  in
  join [] a b

let filter_changes tr =
  let state = tr.start_state in
  let rec collect mask = function
    | [] -> mask
    | filter :: rest ->
      match filter tr with
      | Allow -> collect mask rest
      | Cancel -> Cancel
      | Protect ranges ->
        let ranges =
          match mask with
          | Protect existing -> join_ranges existing ranges
          | Allow -> ranges
          | Cancel -> invariant ()
        in
        collect (Protect ranges) rest
  in
  let create changes map_back =
    new_transaction state changes
      (Option.map (fun selection -> Editor_selection.map selection map_back) tr.explicit_selection)
      (State_effect.map_effects tr.effects map_back) tr.annotations tr.scroll_into_view
  in
  match collect Allow (facet state change_filter) with
  | Allow -> tr
  | Cancel ->
    create (Change_set.empty (Text.length state.doc)) (Change_desc.inverted (Change_set.desc tr.changes))
  | Protect ranges ->
    let changes, removed = Change_set.filter tr.changes ranges in
    let map_back = Change_desc.inverted (Change_desc.map removed (Change_set.desc changes)) in
    create changes map_back

let extend_transaction tr =
  let state = tr.start_state in
  let one extender spec =
    match extender tr with
    | None -> spec
    | Some { added_effects = []; added_annotations = [] } -> spec
    | Some { added_effects; added_annotations } ->
      let base = match spec with None -> resolve_existing tr | Some spec -> spec in
      let length = Change_set.new_length tr.changes in
      let extension = resolve_spec state length
          (Transaction.spec ~effects:added_effects ~annotations:added_annotations ()) in
      Some (merge_specs base extension true)
  in
  match List.fold_right one (facet state transaction_extender) None with
  | None -> tr
  | Some spec ->
    new_transaction state tr.changes tr.explicit_selection spec.resolved_effects
      spec.resolved_annotations spec.resolved_scroll

let rec resolve_transaction state specs ~filter =
  let length = Text.length state.doc in
  let first, rest =
    match specs with
    | first :: rest -> first, rest
    | [] -> Transaction.spec (), []
  in
  let spec, filter =
    List.fold_left (fun (previous, filter) next ->
        let length =
          if next.spec_sequential then Change_set.new_length previous.resolved_changes else length
        in
        let merged = merge_specs previous (resolve_spec state length next) next.spec_sequential in
        merged, (filter && next.spec_filter))
      (resolve_spec state length first, filter && first.spec_filter) rest
  in
  let tr = create_resolved state spec in
  extend_transaction (if filter then filter_transaction tr else tr)

and filter_transaction tr =
  let state = tr.start_state in
  List.fold_right (fun filter tr ->
      match filter tr with
      | Transaction tr -> tr
      | Specs specs -> resolve_transaction state specs ~filter:false)
    (facet state transaction_filter) (filter_changes tr)

let create_state ?doc ?(selection = Editor_selection.single 0) ?(extensions = Extension.empty)
    ?(clock = fun () -> 0.) () =
  let config = resolve_config extensions Int_map.empty None in
  let constant (type a) (reader : a reader) : a =
    match Int_map.find_opt (Typed_key.id reader.output_key) config.slots with
    | Some (Slot (key, Constant value)) ->
      (match Typed_key.equal reader.output_key key with
       | Some Typed_key.Refl -> value
       | None -> invariant ())
    | Some (Slot (_, Dynamic _)) -> invariant ()
    | None -> reader.default
  in
  let document =
    match doc with
    | None -> Text.empty
    | Some (Change_set.Text text) -> text
    | Some (Change_set.String string) ->
      let line_separator = constant line_separator.reader in
      let line_separator = match line_separator with
        | Some separator when Utf16.length separator > 0 -> line_separator
        | _ -> None in
      Text.of_string ?line_separator string
  in
  Editor_selection.check selection ~doc_length:(Text.length document);
  let selection =
    if constant allow_multiple_selections.reader then selection else Editor_selection.as_single selection
  in
  build_state config document selection clock Create

type range_change = {
  range : Selection_range.t;
  changes : Change_set.spec option;
  effects : state_effect list;
}

let map_range mapping range = Selection_range.map range mapping

let change_by_range state f =
  let length = Text.length state.doc in
  let changes, ranges, effects =
    match Editor_selection.ranges state.selection with
    | [] -> invariant ()
    | first :: rest ->
      let first = f first in
      let initial = resolve_changes state length first.changes, [first.range], first.effects in
      List.fold_left (fun (changes, reversed, effects) range ->
          let result = f range in
          let next = resolve_changes state length result.changes in
          let mapped = Change_set.map next (Change_set.desc changes) in
          let map_existing = Change_set.desc mapped in
          let map_new = Change_set.map_desc changes ~before:true (Change_set.desc next) in
          let ranges = map_range map_new result.range :: List.map (map_range map_existing) reversed in
          let effects =
            State_effect.map_effects effects map_existing @ State_effect.map_effects result.effects map_new
          in
          Change_set.compose changes mapped, ranges, effects)
        initial rest
  in
  let selection =
    Editor_selection.create ~main_index:(Editor_selection.main_index state.selection) (List.rev ranges)
  in
  Transaction.spec ~changes:(Change_set.Set changes) ~selection ~effects ()

let to_text state string = Text.of_string ?line_separator:(split_separator state) string

let replace_selection state insert =
  let text =
    match insert with Change_set.String string -> to_text state string | Change_set.Text text -> text
  in
  change_by_range state (fun range ->
      let from = Selection_range.from range in
      {
        range = Selection_range.cursor ~assoc:(-1) (from + Text.length text);
        changes = Some (Change_set.Edit {
            from; to_ = Some (Selection_range.to_ range); insert = Some (Change_set.Text text);
          });
        effects = [];
      })

let default_line_break =
  Text.slice_string (Text.of_lines [Utf16.empty; Utf16.empty]) ()
let line_break state = Option.value ~default:default_line_break (split_separator state)

let slice_doc state ?from ?to_ () =
  Text.slice_string state.doc ?from ?to_ ~line_separator:(line_break state) ()

let replace_property name value properties =
  if List.mem_assoc name properties then
    List.map (fun (key, previous) -> key, if String.equal name key then value else previous) properties
  else properties @ [name, value]

let to_json ?(fields = []) state =
  let props = [
    "doc", Json.String (slice_doc state ());
    "selection", Editor_selection.to_json state.selection;
  ] in
  Json.Object (List.fold_left (fun props (name, State_field.Field field) ->
      match field_opt state field with
      | None -> props
      | Some value ->
        match field.to_json with
        | None -> invalid_arg ("Missing to_json for field " ^ name)
        | Some encode -> replace_property name (encode value state) props)
      props fields)

let from_json ?extensions ?clock ?(fields = []) = function
  | Json.Object props ->
    (match List.assoc_opt "doc" props with
     | Some (Json.String doc) ->
       let selection =
         Editor_selection.of_json (Option.value ~default:Json.Null (List.assoc_opt "selection" props))
       in
       let inits =
         List.filter_map (fun (name, State_field.Field field) ->
             match List.assoc_opt name props with
             | None -> None
             | Some value ->
               Some (State_field.init field (fun state ->
                   match field.from_json with
                   | None -> invalid_arg ("Missing from_json for field " ^ name)
                   | Some decode -> decode value state))) fields
       in
       let extensions =
         Extension.group (inits @ Option.to_list extensions)
       in
       create_state ~doc:(Change_set.String doc) ~selection ~extensions ?clock ()
     | _ -> invalid_arg "Invalid JSON representation for EditorState")
  | _ -> invalid_arg "Invalid JSON representation for EditorState"

let phrases : ((string * string) list, _) facet =
  Facet.define_list ()

let phrase state ?(insert = []) text =
  let text =
    Option.value ~default:text (List.find_map (List.assoc_opt text) (facet state phrases))
  in
  match insert with
  | [] -> text
  | _ ->
    let args = Array.of_list insert in
    let length = String.length text in
    let result = Buffer.create length in
    let rec parse_digit at =
      if at < length && text.[at] >= '0' && text.[at] <= '9' then parse_digit (at + 1)
      else at
    in
    let rec copy at =
      if at < length then
        match text.[at] with
        | '$' when at + 1 < length && text.[at + 1] = '$' ->
          Buffer.add_char result '$';
          copy (at + 2)
        | '$' ->
          let stop = parse_digit (at + 1) in
          let index =
            if stop = at + 1 then Some 1
            else
              let rec accumulate i n =
                if i = stop then Some n
                else if n > Array.length args / 10 then None
                else accumulate (i + 1) ((n * 10) + (Char.code text.[i] - Char.code '0'))
              in
              accumulate (at + 1) 0
          in
          (match index with
           | Some n when n > 0 && n <= Array.length args -> Buffer.add_string result args.(n - 1)
           | _ -> Buffer.add_substring result text at (stop - at));
          copy stop
        | ch ->
          Buffer.add_char result ch;
          copy (at + 1)
    in
    copy 0;
    Buffer.contents result

module Language_data = struct
  type 'a key = 'a Typed_key.t
  type value = Value : 'a key * 'a -> value
  type side = Before | At | After
  type provider = editor_state -> int -> side -> value list list
  type block_comment = { opening : Utf16.t; closing : Utf16.t }
  type comment_tokens = { line : Utf16.t option; block : block_comment option }

  let word_chars : Utf16.t key = Typed_key.create ()
  let indent_on_input : (Utf16.t -> bool) key = Typed_key.create ()
  let comment_tokens : comment_tokens key = Typed_key.create ()

  let get (type a) (key : a key) (Value (other, value)) : a option =
    match Typed_key.equal key other with
    | Some Typed_key.Refl -> Some value
    | None -> None
end

let language_data : (Language_data.provider, _) facet = Facet.define_list ()

let language_data_at state ?(side = Language_data.Before) key position =
  facet state language_data
  |> List.concat_map (fun provider ->
      provider state position side |> List.filter_map (List.find_map (Language_data.get key)))

let char_categorizer state pos =
  let word_chars = first_or Utf16.empty (language_data_at state Language_data.word_chars pos) in
  Char_category.categorizer ~word_chars

let word_at state pos =
  let line = Text.line_at state.doc pos in
  let classify = char_categorizer state pos in
  let text = line.text and offset = pos - line.from in
  let length = Utf16.length text in
  let rec scan_left start =
    if start <= 0 then start
    else
      let previous = Grapheme.find_cluster_break ~forward:false text start in
      if classify (Utf16.sub text previous (start - previous)) = Char_category.Word then
        scan_left previous
      else start
  in
  let rec scan_right finish =
    if finish >= length then finish
    else
      let next = Grapheme.find_cluster_break text finish in
      if classify (Utf16.sub text finish (next - finish)) = Char_category.Word then scan_right next
      else finish
  in
  let start = scan_left offset and finish = scan_right offset in
  if start = finish then None
  else Some (Selection_range.range ~anchor:(line.from + start) (line.from + finish))

module Editor_state = struct
  type t = editor_state

  type nonrec range_change = range_change = {
    range : Selection_range.t;
    changes : Change_set.spec option;
    effects : state_effect list;
  }

  type nonrec change_filter_result = change_filter_result = Allow | Cancel | Protect of (int * int) list
  type nonrec transaction_filter_result = transaction_filter_result =
    | Transaction of transaction
    | Specs of transaction_spec list

  type nonrec transaction_extension = transaction_extension = {
    added_effects : state_effect list;
    added_annotations : annotation list;
  }

  module Language_data = Language_data

  let create = create_state
  let doc state = state.doc
  let selection state = state.selection
  let field = field
  let field_opt = field_opt
  let facet = facet
  let read_facet = read_facet
  let update state specs = resolve_transaction state specs ~filter:true
  let changes state spec = resolve_changes state (Text.length state.doc) (Some spec)
  let change_by_range = change_by_range
  let replace_selection = replace_selection
  let to_text = to_text
  let slice_doc = slice_doc
  let to_json = to_json
  let from_json = from_json
  let allow_multiple_selections = allow_multiple_selections
  let tab_size_facet = tab_size_facet
  let tab_size state = facet state tab_size_facet
  let line_separator = line_separator
  let line_break = line_break
  let read_only_facet = read_only_facet
  let read_only state = facet state read_only_facet
  let phrases = phrases
  let phrase = phrase
  let language_data = language_data
  let language_data_at = language_data_at
  let char_categorizer = char_categorizer
  let word_at = word_at
  let change_filter = change_filter
  let transaction_filter = transaction_filter
  let transaction_extender = transaction_extender

  type command = state:t -> dispatch:(transaction -> unit) -> bool
end
