open Codemirror_ml_language
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let () =
  let input =
    Input.Text.of_utf8
      "#!/usr/bin/env lua\n--[=[🙂 ]]\ncomment]=]\nlocal s = [==[😀 ]=]\nlong string]==]\nreturn 0xA23p-4"
  in
  let parser =
    Codemirror_ml_lang_lua.lua () |> Language.Support.language |> Language.parser
  in
  let tree = Parser.parse parser (Input.of_text input) in
  let highlighter =
    let open Highlight in
    Highlighter.of_tags
      [
        ([ Tags.comment ], "comment");
        ([ Tags.keyword ], "keyword");
        ([ Tags.string ], "string");
        ([ Tags.number ], "number");
      ]
  in
  let spans = ref [] in
  let put_style from to_ style =
    let text = Input.Text.slice input ~from ~to_ |> Input.Text.to_wtf8 in
    spans := (style, text) :: !spans
  in
  Highlight.highlight_tree ~put_style tree [ highlighter ];
  let expected =
    [
      ("comment", "#!/usr/bin/env lua");
      ("comment", "--[=[🙂 ]]\ncomment]=]");
      ("keyword", "local");
      ("string", "[==[😀 ]=]\nlong string]==]");
      ("keyword", "return");
      ("number", "0xA23p-4");
    ]
  in
  if List.rev !spans <> expected then
    failwith "Unexpected Lua highlight spans for leveled UTF-16 tokens"
