module Key = Codemirror_ml_state.Typed_key

type 'a key = { name : string; id : 'a Key.t }
type payload = Payload : 'a key * 'a -> payload

type t = {
  name : string;
  mutable payloads : payload list;
  mutable default_prevented : bool;
  mutable propagation_stopped : bool;
}

let define name = { name; id = Key.create () }

let create ?(default_prevented = false) (key : 'a key) value =
  { name = key.name; payloads = [Payload (key, value)]; default_prevented;
    propagation_stopped = false }

let plain ?(default_prevented = false) name =
  { name; payloads = []; default_prevented; propagation_stopped = false }

let name t = t.name
let default_prevented t = t.default_prevented
let prevent_default t = t.default_prevented <- true
let propagation_stopped t = t.propagation_stopped
let stop_propagation t = t.propagation_stopped <- true

let add (key : 'a key) value t =
  if key.name <> t.name then invalid_arg "View_event.add";
  t.payloads <- Payload (key, value) :: t.payloads

let get (type a) (key : a key) t : a option =
  let rec find : payload list -> a option = function
  | [] -> None
  | Payload (actual, value) :: tail -> (
      match Key.equal key.id actual.id with
      | Some Key.Refl -> Some value
      | None -> find tail)
  in
  find t.payloads

type pointer = { x : float; y : float; button : int }

let keyboard : Keymap.event key = define "keydown"
let pointer_down : pointer key = define "pointerdown"
let pointer_move : pointer key = define "pointermove"
let pointer_leave : pointer key = define "pointerleave"
let before_input : Codemirror_ml_state.Utf16.t key = define "beforeinput"
