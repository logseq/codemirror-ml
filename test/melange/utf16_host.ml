module Text = Codemirror_ml_melange.Utf16

let round_trip units =
  let text =
    match Text.of_code_units units with
    | Ok text -> text
    | Error _ -> failwith "unexpected invalid code unit"
  in
  assert (Text.length text = Array.length units);
  Array.iteri (fun index unit -> assert (Text.get text index = unit)) units;
  assert (Text.to_code_units text = units);
  text

let () =
  assert (Codemirror_ml_melange.Dom.global_document () = None);
  let split_pair = round_trip [| 0xd83d; 0xde00; 0xd800; 65; 0xdc00 |] in
  assert (Text.to_code_units (Text.sub split_pair 1 3) = [| 0xde00; 0xd800; 65 |]);
  ignore (round_trip [||]);
  ignore (round_trip (Array.init 200_001 (fun index -> index land 0xffff)));
  (match Text.of_code_units [| 65; 0x10000; -1 |] with
   | Error (Invalid_code_unit { index = 1; value = 0x10000 }) -> ()
   | _ -> failwith "expected first invalid code unit");
  print_endline "codemirror-ml Melange UTF-16 host contract passed"
