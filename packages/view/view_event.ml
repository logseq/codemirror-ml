module Key = Codemirror_ml_state.Typed_key

type 'a key = { name : string; id : 'a Key.t }
type payload = Payload : 'a key * 'a -> payload

type t = {
  name : string;
  payloads : payload list;
  mutable default_prevented : bool;
}

let define name = { name; id = Key.create () }

let create ?(default_prevented = false) (key : 'a key) value =
  { name = key.name; payloads = [ Payload (key, value) ]; default_prevented }

let plain ?(default_prevented = false) name =
  { name; payloads = []; default_prevented }

let with_payload t (key : 'a key) value =
  if key.name <> t.name then invalid_arg "View event name mismatch";
  { t with payloads = Payload (key, value) :: t.payloads }

let name t = t.name
let default_prevented t = t.default_prevented
let prevent_default t = t.default_prevented <- true

let get (type a) (key : a key) t : a option =
  let rec find : payload list -> a option = function
    | [] -> None
    | Payload (actual, value) :: rest -> (
        match Key.equal key.id actual.id with
        | Some Key.Refl -> Some value
        | None -> find rest)
  in
  find t.payloads
