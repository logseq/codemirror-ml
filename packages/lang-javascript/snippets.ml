(* Adapted from @codemirror/lang-javascript 6.2.5, src/snippets.ts and
   src/javascript.ts, a202a000e8d3d107d1c340db933d9f09a828308a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

module Autocomplete = Codemirror_ml_autocomplete
module Completion = Autocomplete.Completion
module Editor = Autocomplete.Editor
module Snippet = Autocomplete.Snippet
module Utf16 = Codemirror_ml_state.Utf16

type t = { template : Snippet.template; label : Completion.text; detail : Completion.text }

let units text = Utf16.to_code_units (Utf16.of_utf8 text)

let snippet label detail template =
  { label = units label; detail = units detail; template = Snippet.parse (units template) }

let javascript =
  [
    snippet "function" "definition" "function ${name}(${params}) {\n\t${}\n}";
    snippet "for" "loop" "for (let ${index} = 0; ${index} < ${bound}; ${index}++) {\n\t${}\n}";
    snippet "for" "of loop" "for (let ${name} of ${collection}) {\n\t${}\n}";
    snippet "do" "loop" "do {\n\t${}\n} while (${})";
    snippet "while" "loop" "while (${}) {\n\t${}\n}";
    snippet "try" "/ catch block" "try {\n\t${}\n} catch (${error}) {\n\t${}\n}";
    snippet "if" "block" "if (${}) {\n\t${}\n}";
    snippet "if" "/ else block" "if (${}) {\n\t${}\n} else {\n\t${}\n}";
    snippet "class" "definition" "class ${name} {\n\tconstructor(${params}) {\n\t\t${}\n\t}\n}";
    snippet "import" "named" "import {${names}} from \"${module}\"\n${}";
    snippet "import" "default" "import ${name} from \"${module}\"\n${}";
  ]

let typescript =
  javascript
  @ [
      snippet "interface" "definition" "interface ${name} {\n\t${}\n}";
      snippet "type" "definition" "type ${name} = ${type}";
      snippet "enum" "definition" "enum ${name} {\n\t${}\n}";
    ]

let keywords =
  String.split_on_char ' '
    "break case const continue default delete export extends false finally in instanceof let new return static super switch this throw true typeof var yield"
  |> List.map units

let typescript_keywords =
  keywords @ List.map units [ "declare"; "implements"; "private"; "protected"; "public" ]

let keyword = units "keyword"

let completions host ~typescript:include_typescript =
  let definitions, words =
    if include_typescript then (typescript, typescript_keywords) else (javascript, keywords)
  in
  List.map
    (fun { template; label; detail } ->
      Editor.snippet_completion host template (Completion.make ~detail ~kind:keyword label))
    definitions
  @ List.map (Completion.make ~kind:keyword) words

let completion_source ~typescript =
  { Editor.run =
      (fun host ->
        Complete.if_completable (Editor.complete_from_list (completions host ~typescript)))
  }
