(* Ported from @lezer/css at 78087d942b033f4e5979ca12dfbea76ea2b881a5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

let parser =
  let spec =
    Parser_data.spec ~descendant:Tokens.descendant ~unit_token:Tokens.unit_token
      ~identifiers:Tokens.identifiers
      ~query_identifiers:Tokens.query_identifiers
      ~css_highlighting:Highlighting.css_highlighting
      ~hash_color:Tokens.hash_color ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_css: " ^ message)
