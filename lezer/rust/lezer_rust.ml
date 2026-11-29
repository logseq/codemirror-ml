let parser =
  let spec =
    Parser_data.spec ~closure_param:Tokens.closure_param ~tp_delim:Tokens.tp_delim
      ~literal_tokens:Tokens.literal_tokens ~logic_and:Tokens.logic_and
      ~rust_highlighting:Highlight.rust_highlighting ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_rust: " ^ message)
