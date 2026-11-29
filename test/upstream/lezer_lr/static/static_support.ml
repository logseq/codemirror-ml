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

type highlight_rule = string list * string list

let highlight : (Node_prop.type_scope, highlight_rule list) Node_prop.t =
  Node_prop.create ()

let contextual_highlight_source entries =
  Node_prop.add highlight (fun node_type ->
      List.assoc_opt (Node_type.id node_type) entries)

let highlight_source entries =
  contextual_highlight_source
    (List.map (fun (id, tags) -> (id, [([], tags)])) entries)

let highlight_tags cursor =
  let node_type = Tree_cursor.node_type cursor in
  Option.bind (Node_type.prop node_type highlight) (fun rules ->
      List.find_map
        (fun (context, tags) ->
          if context = [] || Tree_cursor.match_context cursor context then Some tags
          else None)
        rules)

let lookup term entries =
  Parse.Specializer
    ( term,
      fun text _stack ->
        let key = Input.Text.to_wtf8 text in
        List.assoc_opt key entries |> Option.value ~default:(-1) )
