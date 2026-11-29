module State_key = Codemirror_ml_state.Typed_key
module Plugin = Codemirror_ml_view.Extension.View_plugin

let recover (type a b) (key : a State_key.t) (stored_key : b State_key.t)
    (value : b) : a option =
  match State_key.equal key stored_key with
  | Some State_key.Refl -> Some value
  | None -> None

let state_identity () =
  let definition : int State_key.t = State_key.create () in
  let other : int State_key.t = State_key.create () in
  let text : string State_key.t = State_key.create () in
  assert (State_key.id definition <> State_key.id other);
  assert (State_key.id definition <> State_key.id text);
  assert (recover definition definition 42 = Some 42);
  assert (recover definition other 42 = None);
  assert (recover definition text "unrelated" = None)

let view_plugin_identity () =
  let definition : int Plugin.t = Plugin.create () in
  let other : int Plugin.t = Plugin.create () in
  let text : string Plugin.t = Plugin.create () in
  let first_view = [ Plugin.pack text "value"; Plugin.pack definition 42 ] in
  let second_view = [ Plugin.pack definition 17 ] in
  assert (Plugin.uid definition <> Plugin.uid other);
  assert (Plugin.uid definition <> Plugin.uid text);
  assert (Plugin.same definition other = None);
  assert (Plugin.same definition text = None);
  assert (List.find_map (Plugin.project definition) first_view = Some 42);
  assert (List.find_map (Plugin.project definition) second_view = Some 17);
  assert (List.find_map (Plugin.project other) first_view = None);
  assert (List.find_map (Plugin.project text) first_view = Some "value")

let () =
  state_identity ();
  view_plugin_identity ();
  print_endline "typed identity: State witness and View plugin lookup passed"
