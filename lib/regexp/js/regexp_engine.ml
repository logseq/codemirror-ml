type t = Js.Re.t
type input = Js.String.t
type index_pair

external indices : Js.Re.result -> index_pair Js.undefined array = "indices"
[@@mel.get]

external named_indices :
  index_pair Js.undefined array -> index_pair Js.undefined Js.Dict.t option
  = "groups"
[@@mel.get] [@@mel.return undefined_to_opt]

external pair_index : index_pair -> int -> int = "" [@@mel.get_index]

let string_of_units units =
  let length = Array.length units in
  (* Bound the number of arguments passed to String.fromCharCode. Joining
     chunks preserves all code units, even across a split surrogate pair. *)
  let chunk_size = 8192 in
  if length <= chunk_size then Js.String.fromCharCodeMany units
  else
    Array.init (((length - 1) / chunk_size) + 1) (fun chunk ->
        let start = chunk * chunk_size in
        let end_ = start + min chunk_size (length - start) in
        Js.String.fromCharCodeMany (Js.Array.slice ~start ~end_ units))
    |> Js.Array.join ~sep:""

let units_of_string string =
  Array.init (Js.String.length string) (fun index ->
      int_of_float (Js.String.charCodeAt ~index string))

let prepare = string_of_units

let compile pattern flags =
  (* [d] exposes every capture's range. [g] enables lastIndex for search
     unless [y] already enables lastIndex for sticky matching. *)
  let flags = if String.contains flags 'd' then flags else flags ^ "d" in
  let flags =
    if String.contains flags 'g' || String.contains flags 'y' then flags
    else flags ^ "g"
  in
  try Ok (Js.Re.fromStringWithFlags (string_of_units pattern) ~flags)
  with Js.Exn.Error error ->
    Error (Option.value (Js.Exn.message error) ~default:"RegExp compilation failed")

let range pair =
  Option.map
    (fun pair -> (pair_index pair 0, pair_index pair 1))
    (Js.Undefined.toOption pair)

let exec regexp input from =
  try
    Js.Re.setLastIndex regexp from;
    match Js.Re.exec ~str:input regexp with
    | None -> Ok None
    | Some result ->
        let pairs = indices result in
        let named =
          Option.map
            (fun groups ->
              Array.fold_right
                (fun (name, pair) rest ->
                  (units_of_string name, range pair) :: rest)
                (Js.Dict.entries groups) [])
            (named_indices pairs)
        in
        Ok (Some (Array.map range pairs, named))
  with Js.Exn.Error error ->
    Error (Option.value (Js.Exn.message error) ~default:"RegExp execution failed")
