(* Rendering boundary corresponding to upstream src/text.ts. *)

type markup_kind = Plaintext | Markdown
type markup = String of string | Markup of markup_kind * string

type markdown =
  highlight:(language:string -> string -> string option) -> string -> string

let encode = Lezer_common.Input.Text.to_wtf8

let decode bytes =
  match Lezer_common.Input.Text.of_wtf8 bytes with
  | value -> Ok value
  | exception Invalid_argument message -> Error message

let escape_html text =
  let result = Buffer.create (String.length text) in
  String.iter
    (function
      | '\n' -> Buffer.add_string result "<br>"
      | '<' -> Buffer.add_string result "&lt;"
      | '&' -> Buffer.add_string result "&amp;"
      | ch -> Buffer.add_char result ch)
    text;
  Buffer.contents result

let decode_markup : Json_rpc.json -> (markup, string) result = function
  | String text -> Ok (String text)
  | Object fields -> (
      match (List.assoc_opt "kind" fields, List.assoc_opt "value" fields) with
      | Some (String "plaintext"), Some (String text) ->
          Ok (Markup (Plaintext, text))
      | Some (String "markdown"), Some (String text) ->
          Ok (Markup (Markdown, text))
      | _ -> Error "Invalid markup content")
  | _ -> Error "Expected documentation string or markup content"

let doc_to_html ?markdown ~highlight ~default_kind value =
  let kind, text =
    match value with
    | String text -> (default_kind, text)
    | Markup (kind, text) -> (kind, text)
  in
  match (kind, markdown) with
  | Markdown, Some render -> render ~highlight text
  | _ -> escape_html text
