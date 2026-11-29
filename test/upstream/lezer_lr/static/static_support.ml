open Lezer_common
open Lezer_lr

type edit = {
  from : int;
  to_ : int;
  replacement : string;
  changed_golden : string list;
}

type case = {
  name : string;
  doc : string;
  top : string option;
  strict_error : int option;
  golden : string list;
  edit : edit option;
}

let highlight : (Node_prop.type_scope, string list) Node_prop.t =
  Node_prop.create ()

let highlight_source entries =
  Node_prop.add highlight (fun node_type ->
      List.assoc_opt (Node_type.id node_type) entries)

let lookup term entries =
  Parse.Specializer
    ( term,
      fun text _stack ->
        let key = Input.Text.to_wtf8 text in
        List.assoc_opt key entries |> Option.value ~default:(-1) )
