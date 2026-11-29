open Bigarray

type bytecode
type input = (int, int16_unsigned_elt, c_layout) Array1.t
type t = { bytecode : bytecode; names : (int array * int list) list }

external compile_bytecode : int array -> string -> (bytecode, string) result
  = "cm_regexp_compile"

external group_names : bytecode -> string array = "cm_regexp_group_names"

external exec_bytecode : bytecode -> input -> int -> int array option
  = "cm_regexp_exec"

let utf16_of_name name =
  let rec loop i units =
    if i = String.length name then Array.of_list (List.rev units)
    else
      let decoded = String.get_utf_8_uchar name i in
      let code = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
      let units =
        if code < 0x10000 then code :: units
        else
          let supplementary = code - 0x10000 in
          let high = 0xd800 + (supplementary lsr 10) in
          let low = 0xdc00 + (supplementary land 0x3ff) in
          low :: high :: units
      in
      loop (i + Uchar.utf_decode_length decoded) units
  in
  loop 0 []

let compile source flags =
  Result.map
    (fun bytecode ->
      let names = group_names bytecode in
      let groups = Hashtbl.create (Array.length names) in
      let ordered = ref [] in
      Array.iteri
        (fun index name ->
          if name <> "" then
            match Hashtbl.find_opt groups name with
            | None ->
                ordered := name :: !ordered;
                Hashtbl.add groups name [ index ]
            | Some captures -> Hashtbl.replace groups name (index :: captures))
        names;
      let names =
        List.rev_map
          (fun name -> (utf16_of_name name, Hashtbl.find groups name))
          !ordered
      in
      { bytecode; names })
    (compile_bytecode source flags)

let prepare units ~start ~length =
  let input = Array1.create int16_unsigned c_layout length in
  for i = 0 to length - 1 do
    Array1.set input i units.(start + i)
  done;
  input

let slice input ~start ~length = Array1.sub input start length

let exec compiled input from =
  match exec_bytecode compiled.bytecode input from with
  | None -> Ok None
  | Some positions ->
      let captures =
        Array.init (Array.length positions / 2) (fun i ->
            let start = positions.(2 * i) in
            if start < 0 then None else Some (start, positions.((2 * i) + 1)))
      in
      let named =
        match compiled.names with
        | [] -> None
        | names ->
            Some
              (List.map
                 (fun (name, indices) ->
                   (name, List.find_map (Array.get captures) indices))
                 names)
      in
      Ok (Some (captures, named))
  | exception Failure message -> Error message
