let parser =
  let spec =
    Parser_data.spec ~raw_string:Tokens.raw_string ~fallback:Tokens.fallback
      ~cpp_highlighting:Highlight.cpp_highlighting ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_cpp: " ^ message)
