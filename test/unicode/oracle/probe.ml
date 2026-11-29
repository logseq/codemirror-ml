open Codemirror_unicode

let of_hex line =
  if line = "" then Utf16.empty
  else
    let units =
      List.map
        (fun hex -> int_of_string ("0x" ^ hex))
        (String.split_on_char ',' line)
    in
    match Utf16.of_code_units (Array.of_list units) with
    | Ok text -> text
    | Error _ -> failwith "invalid code unit"

let to_hex text =
  Utf16.to_code_units text |> Array.to_list
  |> List.map (Printf.sprintf "%x")
  |> String.concat ","

let navigation text =
  let length = Utf16.length text in
  let result = ref [] in
  let add number = result := string_of_int number :: !result in
  List.iter
    (fun include_extending ->
      List.iter
        (fun forward ->
          for pos = -3 to length + 3 do
            add
              (Grapheme.find_cluster_break ~forward ~include_extending text pos)
          done)
        [ true; false ])
    [ true; false ];
  List.iter
    (fun tab_size ->
      for offset = -1 to length + 1 do
        add (Column.count_column ~to_:offset ~tab_size text)
      done;
      for column = 0 to (length * tab_size) + 1 do
        List.iter
          (fun strict ->
            let result = Column.find_column ~strict ~tab_size ~column text in
            add (Option.value result ~default:(-1)))
          [ true; false ]
      done)
    [ 1; 2; 4; 8 ];
  String.concat "," (List.rev !result)

let transform line =
  let operation, hex =
    match String.split_on_char '\t' line with
    | [ operation; hex ] -> (operation, hex)
    | _ -> failwith "invalid probe request"
  in
  let text = of_hex hex in
  match operation with
  | "N" -> to_hex (Normalize.nfkd text)
  | "C" ->
      let folded =
        Option.map Case.simple_case_fold (Utf16.code_point_at text 0)
      in
      String.concat "/"
        [
          to_hex (Normalize.nfkd text);
          to_hex (Case.to_lowercase text);
          to_hex (Case.to_uppercase text);
          Option.fold ~none:"" ~some:(Printf.sprintf "%x") folded;
        ]
  | "G" -> navigation text
  | _ -> failwith "unknown probe operation"

let () =
  let rec read () =
    match input_line stdin with
    | line ->
        print_endline (transform line);
        read ()
    | exception End_of_file -> ()
  in
  read ()
