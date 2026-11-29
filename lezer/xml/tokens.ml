(* Ported from @lezer/xml 1.0.6 src/tokens.js.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

type context = Outside | Element of { name : int array; parent : context }

(* Tag matching uses the tokenizer's character set, which is distinct from
   the generated DFA's definition of TagName. *)
let name_char ch =
  ch = 45 || ch = 46 || ch = 58 || (ch >= 65 && ch <= 90) || ch = 95
  || (ch >= 97 && ch <= 122) || ch >= 161

let is_space = function 9 | 10 | 13 | 32 -> true | _ -> false

let tag_name_after input offset =
  let rec skip i =
    if is_space (Input.peek input i) then skip (i + 1) else i
  in
  let rec finish i =
    if name_char (Input.peek input i) then finish (i + 1) else i
  in
  let start = skip offset in
  let stop = finish start in
  Array.init (stop - start) (fun i -> Input.peek input (start + i))

let push parent input = Element { name = tag_name_after input 1; parent }

let element_context =
  Stack.tracker ~start:Outside ~strict:false
    ~shift:(fun context term _ input ->
      if term = t_StartTag then push context input else context)
    ~reduce:(fun context term _ _ ->
      match context with
      | Element { parent; _ } when term = t_Element -> parent
      | _ -> context)
    ~reuse:(fun context node _ input ->
      let id = Lezer_common.(Node_type.id (Tree.node_type node)) in
      if id = t_StartTag || id = t_OpenTag then push context input else context)
    ()

let rec has_ancestor name = function
  | Outside -> false
  | Element cx -> name = cx.name || has_ancestor name cx.parent

let start_tag =
  Token.external_ ~contextual:true (fun input stack ->
      if Input.next input = 60 then
        match Input.advance input with
        | 47 ->
            ignore (Input.advance input);
            let name = tag_name_after input 0 in
            if Array.length name = 0 then Input.accept_token input t_incompleteStartCloseTag
            else (
              match Stack.context stack with
              | Some (Element cx) when name = cx.name ->
                  Input.accept_token input t_StartCloseTag
              | Some (Element cx) when has_ancestor name cx.parent ->
                  Input.accept_token ~end_offset:(-2) input t_MissingCloseTag
              | _ -> Input.accept_token input t_mismatchedStartCloseTag)
        | 33 | 63 -> ()
        | _ -> Input.accept_token input t_StartTag)

let scan_to term ending =
  let length = String.length ending in
  Token.external_ (fun input _ ->
      let rec matches offset =
        offset = length
        || (Input.peek input offset = Char.code ending.[offset]
           && matches (offset + 1))
      in
      let rec scan ate next =
        if next < 0 || (next = Char.code ending.[0] && matches 1) then (
          if ate then Input.accept_token input term)
        else scan true (Input.advance input)
      in
      scan false (Input.next input))

let comment_content = scan_to t_commentContent "-->"
let pi_content = scan_to t_piContent "?>"
let cdata_content = scan_to t_cdataContent "]]>"
