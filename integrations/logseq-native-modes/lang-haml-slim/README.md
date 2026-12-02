# HAML and Slim

Link `logseq-native-modes.lang-haml-slim` and use
`Codemirror_ml_lang_haml_slim.haml ()` or `Codemirror_ml_lang_haml_slim.slim ()`.
Both mount the native HTML parser by default. To supply another markup language,
pass its language support as `~base`. The `haml_language` and `slim_language`
values expose template and Ruby highlighting directly.

The OCaml parser emits syntax trees in UTF-16 coordinates. It maintains
indentation-scoped regions for comments, text, and filters. Embedded Ruby uses
the historical native Ruby tokenizer at `9d12b06` through its token callback.
HTML is mounted using Lezer's mixed-parser overlay. This provider uses the
modern language API and syntax-tree highlighter.

## Upstream and scope

- Template tokenization rules are based on the MIT-licensed CodeMirror
  [HAML](https://github.com/codemirror/codemirror5/blob/5.65.18/mode/haml/haml.js)
  and [Slim](https://github.com/codemirror/codemirror5/blob/5.65.18/mode/slim/slim.js)
  modes from 5.65.18. The HTML overlay follows the MIT-licensed CodeMirror
  `@codemirror/lang-jinja` 6.0.1 implementation.
- HAML supports tag selectors, attributes, inline Ruby, multiline Ruby hash
  attributes, and interpolation. Slim supports tag selectors, inline nesting,
  wrapped and bare attributes, Ruby switches and interpolation, and indented
  text and Ruby regions. Wrapped attribute lists can span lines in both
  languages, including HAML's parenthesized attributes.
- Slim's JavaScript, CSS, Markdown, and SCSS filters mount the corresponding
  native grammars. Markdown and SCSS use the first content line's indentation
  as the filter margin. The Logseq catalog resolves fenced Markdown languages.
  Other filters beyond Ruby, HTML, and HAML's preserve filter are plain text.
  Individual Ruby attribute values are line-local. Spaces in a value are
  supported inside strings and balanced brackets. At the top level a space ends
  the value.
- Tab indentation uses a width of four columns. The parser computes regions from
  the input on every parse. Indent and fold services are outside this provider.
