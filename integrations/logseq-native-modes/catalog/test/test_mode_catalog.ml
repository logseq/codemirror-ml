module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
open Lezer_common

let parse mode source =
  match Logseq_native_modes.find mode with
  | Some language ->
      Parser.parse (Language.parser language) (Input.of_text (Input.Text.of_utf8 source))
  | None -> failwith ("Missing provider for " ^ mode)

let () =
  let highlighter = Highlight.Highlighter.of_tags [[Highlight.Tags.number], "number"] in
  let tokenize mode source =
    let tree = parse mode source in
    let spans = ref [] in
    Highlight.highlight_tree tree [highlighter]
      ~put_style:(fun first last _ -> spans := (first, last) :: !spans);
    !spans
  in
  List.iter
    (fun mode ->
      if tokenize mode "# 😀\nputs 42\n" <> [(10, 12)] then
        failwith ("Invalid Ruby number span for " ^ mode))
    ["Ruby"; "text/x-ruby"; "example.rb"];
  List.iter
    (fun (mode, source) ->
      let first = Codemirror_ml_state.Utf16.(length (of_utf8 source)) in
      if tokenize mode (source ^ "42\n") <> [(first, first + 2)] then
        failwith ("Invalid UTF-16 number span for " ^ mode))
    [ "clojure", "; 😀\n(def answer "
    ; "ocaml", "(* 😀 *)\nlet answer = "
    ; "erlang", "% 😀\nanswer() -> "
    ; "go", "// 😀\npackage main\nconst answer = "
    ; "rust", "// 😀\nfn answer() -> i32 { "
    ; "elixir", "# 😀\nanswer = "
    ];
  List.iter (fun mode -> ignore (parse mode "\n"))
    (Logseq_native_modes.names ())
