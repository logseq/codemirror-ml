(* Adapted from Lezer Common 1.5.7, tree.ts. See LICENSE. *)
type type_scope = |
type tree_scope = |
type _ scope = Type : type_scope scope | Tree : tree_scope scope
type _ token = ..
type (_, _) equality = Equal : ('a, 'a) equality

type ('scope, 'a) t = {
  id : int;
  scope : 'scope scope;
  token : 'a token;
  equal : 'b. 'b token -> ('a, 'b) equality option;
  deserialize : string -> 'a;
  combine : ('a -> 'a -> 'a) option;
}

let next_id = Atomic.make 0

let make (type a) scope ?deserialize ?combine () : (_, a) t =
  (* The ID indexes the store. The fresh token proves the payload type. *)
  let module Key = struct
    type _ token += Token : a token
  end in
  let equal : type b. b token -> (a, b) equality option = function
    | Key.Token -> Some Equal
    | _ -> None
  in
  let deserialize =
    match deserialize with
    | Some decode -> decode
    | None ->
        fun _ ->
          invalid_arg "This node type doesn't define a deserialize function"
  in
  {
    id = Atomic.fetch_and_add next_id 1;
    scope;
    token = Key.Token;
    equal;
    deserialize;
    combine;
  }

let create ?deserialize ?combine () = make Type ?deserialize ?combine ()
let create_tree ?deserialize ?combine () = make Tree ?deserialize ?combine ()
let scope prop = prop.scope
let deserialize prop = prop.deserialize

type 'scope binding = Binding : ('scope, 'a) t * 'a -> 'scope binding

let bind prop value = Binding (prop, value)
let add prop lookup node = Option.map (bind prop) (lookup node)

module Store = Map.Make (Int)

type 'scope store = 'scope binding Store.t

let empty = Store.empty

let get (type scope a) (prop : (scope, a) t) store : a option =
  match Store.find_opt prop.id store with
  | None -> None
  | Some (Binding (key, value)) -> (
      match prop.equal key.token with Some Equal -> Some value | None -> None)

let get_or (type scope a) (prop : (scope, a) t) store ~(default : a) : a =
  (* Check membership first to avoid both a temporary option on hit and an
     exception on miss. *)
  if not (Store.mem prop.id store) then default
  else
    let (Binding (key, value)) = Store.find prop.id store in
    match prop.equal key.token with Some Equal -> value | None -> default

let bindings store = List.map snd (Store.bindings store)
let set (Binding (prop, _) as binding) store = Store.add prop.id binding store

let set_combining (Binding (prop, value) as binding) store =
  match prop.combine with
  | Some combine -> (
      match get prop store with
      | Some old -> set (bind prop (combine old value)) store
      | None -> set binding store)
  | None -> set binding store

let of_bindings bindings =
  List.fold_left (fun store binding -> set binding store) empty bindings

let split_names = String.split_on_char ' '
let closed_by = create ~deserialize:split_names ()
let opened_by = create ~deserialize:split_names ()
let group = create ~deserialize:split_names ()

type isolate = Ltr | Rtl | Auto

let isolate =
  create
    ~deserialize:(function
      | "" | "auto" -> Auto
      | "ltr" -> Ltr
      | "rtl" -> Rtl
      | value -> invalid_arg ("Invalid value for isolate: " ^ value))
    ()

let context_hash : (tree_scope, int) t = create_tree ()
let look_ahead : (tree_scope, int) t = create_tree ()
