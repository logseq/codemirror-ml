type context = Python_tokens.context

let parser =
  let spec =
    Parser_data.spec ~legacy_print:Python_tokens.legacy_print
      ~indentation:Python_tokens.indentation ~newlines:Python_tokens.newlines
      ~strings:Python_tokens.strings ~track_indent:Python_tokens.track_indent
      ~python_highlighting:Python_highlighting.source ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_python: " ^ message)
