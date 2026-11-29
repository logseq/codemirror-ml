(* Adapted from CodeMirror's state/src/config.ts (MIT, Marijn Haverbeke and contributors). *)

module Key = Codemirror_ml_typed_key.Make ()
module Fields = Map.Make (Int)

type 'a field = {
  key : 'a Key.t;
  name : string;
  equal : 'a -> 'a -> bool;
  combine : ('a -> 'a -> 'a) option;
}

type binding = Binding : 'a field * 'a -> binding
type t = { bindings : binding Fields.t; reverse_order : int list }
type conflict = Conflict of string

let field ?combine ~equal name = { key = Key.create (); name; equal; combine }
let empty = { bindings = Fields.empty; reverse_order = [] }

let get : type a. t -> a field -> a option =
 fun config field ->
  match Fields.find_opt (Key.uid field.key) config.bindings with
  | None -> None
  | Some (Binding (other, value)) -> (
      match Key.same field.key other.key with
      | Some Type.Equal -> Some value
      | None -> None)

let set config field value =
  let uid = Key.uid field.key in
  let reverse_order =
    if Fields.mem uid config.bindings then config.reverse_order else uid :: config.reverse_order
  in
  { bindings = Fields.add uid (Binding (field, value)) config.bindings; reverse_order }

let merge result config =
  let rec loop result = function
    | [] -> Ok result
    | uid :: rest ->
        let (Binding (field, value)) = Fields.find uid config.bindings in
        (match get result field with
        | None -> loop (set result field value) rest
        | Some current when field.equal current value -> loop result rest
        | Some current -> (
            match field.combine with
            | None -> Error (Conflict field.name)
            | Some combine -> loop (set result field (combine current value)) rest))
  in
  loop result (List.rev config.reverse_order)

let combine_config ?(defaults = empty) configs =
  let rec loop result = function
    | [] ->
        Ok
          (List.fold_left
             (fun result uid ->
               let (Binding (field, value)) = Fields.find uid defaults.bindings in
               match get result field with Some _ -> result | None -> set result field value)
             result (List.rev defaults.reverse_order))
    | config :: rest -> (
        match merge result config with Error _ as error -> error | Ok result -> loop result rest)
  in
  loop empty configs
