type indent_context = Tokens.indent_context

let parser =
  let open Tokens in
  let spec =
    Parser_data.spec ~indentation ~descendant ~interpolation_end ~unit_token
      ~identifiers ~spaces ~comments ~indented_mixins ~track_indent
      ~css_highlighting:Highlight.css_highlighting ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_sass: " ^ message)
