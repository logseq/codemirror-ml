open Codemirror_ml_language
open Lezer_common
module Html = Codemirror_ml_lang_html
module JavaScript = Codemirror_ml_lang_javascript
module Legacy = Codemirror_ml_legacy_modes

type dialect = Ejs | Erb | Aspx | Jsp

let html = Html.html ()
let javascript = JavaScript.javascript ()
let parser support = Language.parser (Language.Support.language support)
let ruby_parser = Scriptlet_parser.create Legacy.Ruby.ruby
let csharp_parser = Scriptlet_parser.create Legacy.Clike.csharp
let java_parser = Scriptlet_parser.create Legacy.Clike.java

let support name inner inner_support =
  let data = Language.define_language_facet () in
  let html_parser = parser html in
  let html_ranges node =
    if Syntax_node.name node = "Html" then Mix.Include else Mix.Skip
  in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        match Syntax_node.name node with
        | "Template" ->
            Some
              {
                Mix.parser = html_parser;
                overlay = Some (Mix.Predicate html_ranges);
                bracketed = false;
              }
        | "Script" ->
            Some { Mix.parser = inner; overlay = None; bracketed = false }
        | _ -> None)
  in
  let outer = Parser.with_wrapper (Template_parser.create data) wrap in
  Language.Support.create (Language.create ~name data outer)
    ~support:
      (Codemirror_ml_state.Extension.group
         [ Language.Support.support html; inner_support ])

let ejs =
  support "ejs" (parser javascript) (Language.Support.support javascript)

let erb = support "erb" ruby_parser Codemirror_ml_state.Extension.empty
let aspx = support "aspx" csharp_parser Codemirror_ml_state.Extension.empty
let jsp = support "jsp" java_parser Codemirror_ml_state.Extension.empty

let htmlembedded = function Ejs -> ejs | Erb -> erb | Aspx -> aspx | Jsp -> jsp
