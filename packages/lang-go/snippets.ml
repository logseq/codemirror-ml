(* Adapted from @codemirror/lang-go 6.0.1, src/snippets.ts, at
   b6aa0b765989c9bc0924def77fdef2f25be5ca70. See LICENSE. *)

open Codemirror_ml_autocomplete
open Codemirror_ml_state

let text value = Utf16.of_utf8 value |> Utf16.to_code_units

let snippet ?detail label source =
  let template = Snippet.parse (text source) in
  let apply =
    Completion.Custom
      (fun (view : Complete.completion_view) completion ~from ~to_ ->
        view.apply_snippet template completion ~from ~to_)
  in
  Completion.make ~kind:(text "keyword") ?detail:(Option.map text detail)
    ~apply (text label)

let snippets =
  [
    snippet "func" ~detail:"declaration"
      "func ${name}(${params}) ${type} {\n\t${}\n}";
    snippet "func" ~detail:"method declaration"
      "func (${receiver}) ${name}(${params}) ${type} {\n\t${}\n}";
    snippet "var" ~detail:"declaration" "var ${name} = ${value}";
    snippet "type" ~detail:"declaration" "type ${name} ${type}";
    snippet "const" ~detail:"declaration" "const ${name} = ${value}";
    snippet "type" ~detail:"alias declaration" "type ${name} = ${type}";
    snippet "for" ~detail:"loop" "for ${init}; ${test}; ${update} {\n\t${}\n}";
    snippet "for" ~detail:"range" "for ${i} := range ${value} {\n\t${}\n}";
    snippet "select" ~detail:"statement" "select {\n\t${}\n}";
    snippet "case" "case ${}:\n${}";
    snippet "switch" ~detail:"statement" "switch ${} {\n\t${}\n}";
    snippet "switch" ~detail:"type statement" "switch ${}.(${type}) {\n\t${}\n}";
    snippet "if" ~detail:"block" "if ${} {\n\t${}\n}";
    snippet "if" ~detail:"/ else block" "if ${} {\n\t${}\n} else {\n\t${}\n}";
    snippet "import" ~detail:"declaration" "import ${name} \"${module}\"\n${}";
  ]
