(* Adapted from CodeMirror's state/src/config.ts (MIT, Marijn Haverbeke and contributors). *)

module Key = Codemirror_ml_typed_key.Make ()

type 'a field = {
  key : 'a Key.t;
  name : string;
  equal : 'a -> 'a -> bool;
  combine : ('a -> 'a -> 'a) option;
}

type binding = Binding : 'a field * 'a -> binding
type t = binding list
type conflict = Conflict of string

let field ?combine ~equal name = { key = Key.create (); name; equal; combine }
let empty = []

let rec get : type a. t -> a field -> a option =
 fun config field ->
  match config with
  | [] -> None
  | Binding (other, value) :: rest -> (
      match Key.same field.key other.key with
      | Some Type.Equal -> Some value
      | None -> get rest field)

let set config field value =
  let rec replace = function
    | [] -> [ Binding (field, value) ]
    | Binding (other, _) :: rest when Key.uid field.key = Key.uid other.key ->
        Binding (field, value) :: rest
    | binding :: rest -> binding :: replace rest
  in
  replace config

let rec merge result = function
  | [] -> Ok result
  | Binding (field, value) :: rest -> (
      match get result field with
      | None -> merge (set result field value) rest
      | Some current when field.equal current value -> merge result rest
      | Some current -> (
          match field.combine with
          | None -> Error (Conflict field.name)
          | Some combine -> merge (set result field (combine current value)) rest))

let combine_config ?(defaults = empty) configs =
  let rec loop result = function
    | [] ->
        Ok
          (List.fold_left
             (fun result (Binding (field, value)) ->
               match get result field with Some _ -> result | None -> set result field value)
             result defaults)
    | config :: rest -> (
        match merge result config with Error _ as error -> error | Ok result -> loop result rest)
  in
  loop empty configs
