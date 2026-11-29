(* Adapted from Lezer Common 1.5.7, tree.ts. See LICENSE. *)
type t = {
  name : string;
  id : int;
  top : bool;
  skipped : bool;
  error : bool;
  anonymous : bool;
  mutable props : Node_prop.type_scope Node_prop.store;
}

type prop_source = t -> Node_prop.type_scope Node_prop.binding option

type prop_spec =
  | Binding of Node_prop.type_scope Node_prop.binding
  | Source of prop_source

let define ?name ?(top = false) ?(skipped = false) ?(error = false)
    ?(props = []) id =
  (* Upstream sources see the properties installed by earlier sources on
     this same type. The store is only updated during definition. *)
  let node =
    {
      name = Option.value name ~default:"";
      id;
      top;
      skipped;
      error;
      anonymous = Option.is_none name;
      props = Node_prop.empty;
    }
  in
  List.iter
    (fun spec ->
      let binding =
        match spec with
        | Binding binding -> Some binding
        | Source source -> source node
      in
      Option.iter
        (fun binding -> node.props <- Node_prop.set binding node.props)
        binding)
    props;
  node

let name node = node.name
let id node = node.id
let is_top node = node.top
let is_skipped node = node.skipped
let is_error node = node.error
let is_anonymous node = node.anonymous
let none = define 0
let prop node key = Node_prop.get key node.props
let prop_or node key ~default = Node_prop.get_or key node.props ~default

type selector = Name of string | Id of int

let matches node = function
  | Id id -> node.id = id
  | Name name -> (
      String.equal name node.name
      ||
      match prop node Node_prop.group with
      | Some groups -> List.exists (String.equal name) groups
      | None -> false)

(* JavaScript enumerates array-index property names before other names. *)
let array_index key =
  let length = String.length key in
  if
    length = 0 || length > 10
    || (length > 1 && key.[0] = '0')
    || not (String.for_all (function '0' .. '9' -> true | _ -> false) key)
  then None
  else
    let index = Int64.of_string key in
    if Int64.compare index 4294967295L < 0 then Some index else None

let compare_index (_, left) (_, right) =
  match (left, right) with
  | Some left, Some right -> Int64.compare left right
  | Some _, None -> -1
  | None, Some _ -> 1
  | None, None -> 0

let match_ ?(accept = fun _ -> true) selectors =
  let entries = Hashtbl.create (List.length selectors) in
  let keys =
    List.filter_map
      (fun (key, value) ->
        let first = not (Hashtbl.mem entries key) in
        Hashtbl.replace entries key value;
        if first then Some (key, array_index key) else None)
      selectors
  in
  let direct = Hashtbl.create (List.length keys) in
  List.iter
    (fun (key, _) ->
      let value = Hashtbl.find entries key in
      List.iter
        (fun name -> Hashtbl.replace direct name value)
        (String.split_on_char ' ' key))
    (List.stable_sort compare_index keys);
  let lookup name =
    match Hashtbl.find_opt direct name with
    | Some value when accept value -> Some value
    | _ -> None
  in
  fun node ->
    match lookup node.name with
    | Some _ as found -> found
    | None -> Option.bind (prop node Node_prop.group) (List.find_map lookup)

let extend node sources =
  let props =
    List.fold_left
      (fun props source ->
        match source node with
        | None -> props
        | Some binding ->
            let store = Option.value props ~default:node.props in
            Some (Node_prop.set_combining binding store))
      None sources
  in
  match props with None -> node | Some props -> { node with props }
