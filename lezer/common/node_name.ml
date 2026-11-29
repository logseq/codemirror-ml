(* Formatting rules follow Lezer Common 1.5.7, tree.ts. See LICENSE. *)
let display node_type =
  let name = Node_type.name node_type in
  let word = function
    | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  if Node_type.is_error node_type || String.for_all word name then name
  else
    let out = Buffer.create (String.length name + 2) in
    Buffer.add_char out '"';
    String.iter
      (function
        | '"' -> Buffer.add_string out "\\\""
        | '\\' -> Buffer.add_string out "\\\\"
        | '\b' -> Buffer.add_string out "\\b"
        | '\t' -> Buffer.add_string out "\\t"
        | '\n' -> Buffer.add_string out "\\n"
        | '\012' -> Buffer.add_string out "\\f"
        | '\r' -> Buffer.add_string out "\\r"
        | '\000' .. '\031' as c ->
            Buffer.add_string out (Printf.sprintf "\\u%04x" (Char.code c))
        | c -> Buffer.add_char out c)
      name;
    Buffer.add_char out '"';
    Buffer.contents out
