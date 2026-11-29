open Codemirror_ml_typed_key
open Codemirror_ml_state_typed_key
open Codemirror_ml_view_typed_key

module Check (Key : S) = struct
  let recover (type a b) (key : a Key.t) (stored_key : b Key.t) (value : b) :
      a option =
    match Key.same key stored_key with
    | Some Type.Equal -> Some value
    | None -> None

  let run () =
    let first : int Key.t = Key.create () in
    let second : int Key.t = Key.create () in
    let third : string Key.t = Key.create () in
    let alias = first in
    let values = [ Key.pack first 42; Key.pack third "value" ] in
    assert (Key.uid first = Key.uid alias);
    assert (Key.uid first <> Key.uid second);
    assert (Key.uid first <> Key.uid third);
    assert (recover alias first 42 = Some 42);
    assert (Key.same first second = None);
    assert (Key.same first third = None);
    assert (List.find_map (Key.project alias) values = Some 42);
    assert (List.find_map (Key.project second) values = None);
    assert (List.find_map (Key.project third) values = Some "value");
    Key.uid first
end

module Check_effect = Check (Transaction.State_effect)
module Check_annotation = Check (Transaction.Annotation)
module Check_facet = Check (Facet.Key)
module Check_field = Check (Facet.State_field)
module Check_compartment = Check (Facet.Compartment)
module Check_plugin = Check (Extension.View_plugin)

let () =
  let family_uids =
    [
      Check_effect.run ();
      Check_annotation.run ();
      Check_facet.run ();
      Check_field.run ();
      Check_compartment.run ();
      Check_plugin.run ();
    ]
  in
  assert (List.length (List.sort_uniq Int.compare family_uids) = 6);
  print_endline "typed key: identity and typed recovery passed for six families"
