module Key = Codemirror_ml_state.Typed_key

type 'a key = { name : string; id : 'a Key.t }
type payload = Payload : 'a key * 'a -> payload

type t = {
  name : string;
  payload : payload option;
  mutable default_prevented : bool;
}

let define name = { name; id = Key.create () }

let create ?(default_prevented = false) (key : 'a key) value =
  { name = key.name; payload = Some (Payload (key, value)); default_prevented }

let plain ?(default_prevented = false) name =
  { name; payload = None; default_prevented }

let name t = t.name
let default_prevented t = t.default_prevented
let prevent_default t = t.default_prevented <- true

let get (type a) (key : a key) t : a option =
  match t.payload with
  | None -> None
  | Some (Payload (actual, value)) -> (
      match Key.equal key.id actual.id with
      | Some Key.Refl -> Some value
      | None -> None)
