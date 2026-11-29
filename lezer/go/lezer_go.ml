(* Parser bindings for @lezer/go 1.0.1 at
   a419e05c2a992ffbb53411904ee02dde3e728b37. See LICENSE. *)

let parser =
  let spec =
    Parser_data.spec ~semicolon:Tokens.semicolon ~track_tokens:Tokens.track_tokens
      ~go_highlighting:Highlight.go_highlighting ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_go: " ^ message)
