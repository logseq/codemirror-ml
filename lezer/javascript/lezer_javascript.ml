type context = bool

let parser =
  let spec =
    Parser_data.spec ~no_semicolon:Tokens.no_semicolon
      ~no_semicolon_type:Tokens.no_semicolon_type
      ~operator_token:Tokens.operator_token ~jsx:Tokens.jsx
      ~insert_semicolon:Tokens.insert_semicolon
      ~track_newline:Tokens.track_newline ~js_highlight:Highlight.js_highlight ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_javascript: " ^ message)
