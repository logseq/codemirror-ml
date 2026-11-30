(* Mixed parsing follows @codemirror/lang-jinja 6.0.1, src/jinja.ts,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c. See LICENSE. *)

open Codemirror_ml_language
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Parse = Lezer_lr.Parse

let highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("DirectiveStart InterpolationStart %} }}", [ brace ]);
        ("InlineComment! BlockComment!", [ block_comment ]);
        ("Keyword", [ keyword ]);
        ("WordOperator", [ operator_keyword ]);
        ("Identifier", [ variable_name ]);
        ("Property/Identifier Property/Keyword Property/WordOperator Property/Number", [ property_name ]);
        ("Filter/Identifier Filter/Keyword Filter/WordOperator", [ special variable_name ]);
        ("String", [ string ]);
        ("Number", [ number ]);
        ("Operator", [ operator ]);
        ("( )", [ paren ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
        (". : , |", [ punctuation ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid template highlight selector"

let parser =
  Parser_data.spec ~base:Tokens.django_base
    ~inline_comment:Tokens.inline_comment ~block_comment:Tokens.block_comment
    ~classify:Tokens.django_word ()
  |> Parse.deserialize
  |> function
  | Ok parser -> Parse.configure ~props:[ highlighting ] parser
  | Error message -> failwith ("Invalid template parser tables: " ^ message)

let language name opening closing parser =
  let open Language.Data in
  let block =
    { opening = Input.Text.of_utf8 opening; closing = Input.Text.of_utf8 closing }
  in
  let language_data =
    set comment_tokens { line = None; block = Some block } empty
  in
  Language.Lr_language.define ~name ~language_data parser

let django_language = language "django" "{% comment %}" "{% endcomment %}" parser

let tornado_language =
  Parse.configure ~top:"TornadoTemplate"
    ~tokenizers:[ (Tokens.django_base, Tokens.tornado_base) ]
    ~specializers:[ (Tokens.django_word, Tokens.tornado_word) ]
    parser
  |> language "tornado" "{#" "#}"

let default_base = lazy (Codemirror_ml_lang_html.html ())

let with_base template base =
  let base = match base with Some base -> base | None -> Lazy.force default_base in
  let parser = Language.parser (Language.Support.language base) in
  let overlay node =
    if Syntax_node.name node = "Text" then Mix.Include else Mix.Skip
  in
  let wrap =
    Mix.parse_mixed (fun node _ ->
        if Node_type.is_top (Syntax_node.node_type node) then
          Some { Mix.parser; overlay = Some (Mix.Predicate overlay); bracketed = false }
        else None)
  in
  let mixed = Language.Lr_language.configure ~wrap template in
  Language.Support.create ~support:(Language.Support.support base)
    (Language.Lr_language.language mixed)

let django ?base () = with_base django_language base
let tornado ?base () = with_base tornado_language base
