(* Test callbacks follow @lezer/generator/test/test-cases.ts.
   MIT, copyright (C) 2018 Marijn Haverbeke and others. *)
open Lezer_common
open Lezer_lr

type example = {
  name : string;
  grammar : string;
  strict : bool;
  top : string option;
  dialect : string option;
  text : string;
  tree : string;
  spans : string;
  properties : (int * string * string list) list;
}

let deserialize spec =
  match Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> failwith message

let tag = Node_prop.create ~deserialize:Fun.id ()

let specialize table text _stack =
  List.assoc_opt (Input.Text.to_wtf8 text) table |> Option.value ~default:(-1)

let brace_tokenizer ~open_ ~close ~dot =
  let module Stream = Token.Input_stream in
  Token.external_ (fun input _stack ->
      let code = Stream.next input in
      let term =
        if code = Char.code '{' then Some open_
        else if code = Char.code '}' then Some close
        else if code = Char.code '.' then Some dot
        else None
      in
      Option.iter
        (fun term ->
          ignore (Stream.advance input);
          Stream.accept_token input term)
        term)

let input text = Input.of_text (Input.Text.of_wtf8 text)

let parse ?fragments ?ranges parser text =
  Parse.parse ?fragments ?ranges parser (input text)

let equal_int label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %d, got %d" label expected actual)

let equal_string label expected actual =
  if expected <> actual then
    let expected_length = String.length expected in
    let actual_length = String.length actual in
    let common_length = min expected_length actual_length in
    let rec common_prefix index =
      if index < common_length && expected.[index] = actual.[index] then
        common_prefix (index + 1)
      else index
    in
    let mismatch = common_prefix 0 in
    let excerpt value =
      let from = max 0 (mismatch - 20) in
      String.sub value from (min (String.length value - from) 100)
    in
    failwith
      (Printf.sprintf "%s differs at byte %d: expected %S, got %S" label
         mismatch (excerpt expected) (excerpt actual))

let check label condition = if not condition then failwith label

let check_tree expected tree =
  equal_string "tree" expected (Tree.to_string tree)
