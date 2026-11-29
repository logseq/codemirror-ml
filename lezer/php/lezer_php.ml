let parser =
  let spec =
    Parser_data.spec ~expression:Tokens.expression
      ~interpolated:Tokens.interpolated ~semicolon:Tokens.semicolon
      ~eof_token:Tokens.eof_token ~php_highlighting:Highlight.php_highlighting
      ~keywords:Tokens.keywords ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_php: " ^ message)
