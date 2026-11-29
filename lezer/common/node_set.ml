(* Adapted from Lezer Common 1.5.7, tree.ts. See LICENSE. *)
type t = Node_type.t array

let create types =
  let types = Array.copy types in
  Array.iteri
    (fun index node ->
      if Node_type.id node <> index then
        invalid_arg
          "Node type ids should correspond to array positions when creating a \
           node set")
    types;
  types

let get types id = types.(id)
let types = Array.copy

let extend types sources =
  Array.map (fun node -> Node_type.extend node sources) types
