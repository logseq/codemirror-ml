(* Ported from @lezer/html 1.3.13 src/index.js at
   36d7e20ef97982ed97e27ab63151326b8ed2ba53. See LICENSE.upstream. *)

include Content

type context = Tokens.context

let parser =
  let spec =
    Parser_data.spec ~script_tokens:Tokens.script_tokens
      ~style_tokens:Tokens.style_tokens ~textarea_tokens:Tokens.textarea_tokens
      ~end_tag:Tokens.end_tag ~tag_start:Tokens.tag_start
      ~comment_content:Tokens.comment_content
      ~element_context:Tokens.element_context
      ~html_highlighting:Highlighting.html_highlighting ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_html: " ^ message)
