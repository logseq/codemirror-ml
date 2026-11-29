module Key = Codemirror_ml_state.Typed_key

type 'a key = { name : string; id : 'a Key.t }
type payload = Payload : 'a key * 'a -> payload

type t = {
  name : string;
  mutable payloads : payload list;
  on_prevent_default : unit -> unit;
  mutable default_prevented : bool;
  mutable propagation_stopped : bool;
}

let define name = { name; id = Key.create () }

let create ?(default_prevented = false) ?(on_prevent_default = fun () -> ())
    (key : 'a key) value =
  { name = key.name; payloads = [ Payload (key, value) ]; on_prevent_default;
    default_prevented; propagation_stopped = false }

let plain ?(default_prevented = false) name =
  { name; payloads = []; on_prevent_default = (fun () -> ());
    default_prevented; propagation_stopped = false }

let name t = t.name
let default_prevented t = t.default_prevented
let prevent_default t =
  if not t.default_prevented then (
    t.default_prevented <- true;
    t.on_prevent_default ())

let propagation_stopped t = t.propagation_stopped
let stop_propagation t = t.propagation_stopped <- true

let add (key : 'a key) value t =
  if key.name <> t.name then invalid_arg "View_event.add";
  t.payloads <- Payload (key, value) :: t.payloads

let get (type a) (key : a key) t : a option =
  let rec find : payload list -> a option = function
    | [] -> None
    | Payload (actual, value) :: rest -> (
        match Key.equal key.id actual.id with
        | Some Key.Refl -> Some value
        | None -> find rest)
  in
  find t.payloads

type pointer = { x : float; y : float; button : int }
type widget_target = { widget : Decoration.Widget.t; from : int }

let keyboard : Keymap.event key = define "keydown"
let pointer_down : pointer key = define "pointerdown"
let pointer_move : pointer key = define "pointermove"
let pointer_leave : pointer key = define "pointerleave"
let cursor_key_down : Rectangular_selection.key_event key = define "keydown"
let cursor_key_up : Rectangular_selection.key_event key = define "keyup"
let cursor_mouse_move : Rectangular_selection.modifiers key = define "mousemove"
let cursor_pointer_move : Rectangular_selection.modifiers key = define "pointermove"
let drop_cursor_over : (float * float) key = define "dragover"
let drop_cursor_leave : bool key = define "dragleave"
let before_input : Codemirror_ml_state.Utf16.t key = define "beforeinput"
let paste : Clipboard.paste_payload key = define "paste"
let widget_click : widget_target key = define "click"
