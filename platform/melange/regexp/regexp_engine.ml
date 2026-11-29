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

let string_of_units units ~start ~length =
  (* Bound the number of arguments passed to String.fromCharCode. Joining
     chunks preserves all code units, even across a split surrogate pair. *)
  let chunk_size = 8192 in
  let from_chunk start length =
    let end_ = start + length in
    let chunk =
      if length = Array.length units then units
      else Js.Array.slice ~start ~end_ units
    in
    Js.String.fromCharCodeMany chunk
  in
  if length <= chunk_size then from_chunk start length
  else
    Array.init (((length - 1) / chunk_size) + 1) (fun chunk ->
        let offset = chunk * chunk_size in
        from_chunk (start + offset) (min chunk_size (length - offset)))
    |> Js.Array.join ~sep:""

let units_of_string string =
  Array.init (Js.String.length string) (fun index ->
      int_of_float (Js.String.charCodeAt ~index string))

let prepare = string_of_units

external slice_string : Js.String.t -> int -> int -> Js.String.t = "slice"
[@@mel.send]

let slice input ~start ~length = slice_string input start (start + length)

let compile pattern flags =
  (* [d] exposes every capture's range. [g] enables lastIndex for search
     unless [y] already enables lastIndex for sticky matching. *)
  let flags = if String.contains flags 'd' then flags else flags ^ "d" in
  let flags =
    if String.contains flags 'g' || String.contains flags 'y' then flags
    else flags ^ "g"
  in
  try
    let pattern = string_of_units pattern ~start:0 ~length:(Array.length pattern) in
    Ok (Js.Re.fromStringWithFlags pattern ~flags)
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
