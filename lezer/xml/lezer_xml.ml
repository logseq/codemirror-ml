(* @lezer/xml 1.0.6, 99f043a01c6a034573cafd47f9cf3338744fea5e.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

type context = Tokens.context

let parser =
  let spec =
    Parser_data.spec ~start_tag:Tokens.start_tag
      ~comment_content:Tokens.comment_content ~pi_content:Tokens.pi_content
      ~cdata_content:Tokens.cdata_content ~element_context:Tokens.element_context
      ~xml_highlighting:Highlighting.xml_highlighting ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_xml: " ^ message)
