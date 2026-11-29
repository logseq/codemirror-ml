type completion_view = Complete.completion_view = {
  apply_snippet :
    Codemirror_ml_autocomplete.Snippet.template ->
    (completion_view, unit) Codemirror_ml_autocomplete.Completion.t ->
    from:int -> to_:int -> unit;
}

type completion_source = Complete.completion_source

let go_language = Go.go_language
let go = Go.go
let snippets = Snippets.snippets
let local_completion_source = Complete.local_completion_source
let completion_sources = Complete.completion_sources
