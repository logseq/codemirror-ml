# Haxe and HXML legacy stream modes

The reference is `mode/haxe.js` in CodeMirror Legacy Modes 6.5.5
(`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`). The OCaml module exports
`haxe` and `hxml` with separate private states. Both modes report UTF-16
token boundaries, preserve empty styles, and use the default blank-line
and adjacent-token merge behavior.

- Haxe scans ASCII identifiers, types, keywords, attributes, atoms, numbers,
  punctuation, directives, metadata, operators, comments, escaped quoted
  strings, and context-sensitive `~/…/` literals. Block comments and quotes
  carry across lines. Comments and whitespace preserve the previous regexp
  and keyword context. Metadata uses the `meta` style without invoking the
  upstream parser's unreachable bare-`@` continuation.
- The continuation stack classifies definitions, local references, and
  properties in declarations, functions, loops, catches, and expressions.
  It reproduces upstream recovery on incomplete input and records delimiter,
  variable declaration, statement, and switch contexts for indentation.
  Indentation uses token columns and tab expansion, except in continuing
  comments or strings where it returns zero.
- Haxe advertises line and block comments and the `^\s*[{}]$` indentation-on-input
  pattern. HXML advertises only `#` line comments. Neither mode supplies
  electric-input metadata. HXML supplies no indentation callback.
- HXML recognizes options only at the start of a line. A leading
  `-D` or `--D` uses the style `keyword c`. Single-quoted strings carry
  across lines and a leading `#` takes precedence even in a continuing
  string. Other input consumes one code unit with no style.
- The pinned Language default copy transfers each state field and copies the
  continuation array, sharing its lexical frames. Mid-line copies can observe
  the first assignment of a shared frame's alignment. At line boundaries
  the only first assignment on a shared frame is unaligned, the same value
  indentation already uses for an unset frame. Tokenizer, bindings, and
  continuation-stack updates stay local to the state being advanced.

Exercise both exports against the upstream tokenizer and StringStream with
the same fixtures in native OCaml and Melange. Cover partial tokens, style
overrides, scope exit, malformed input, UTF-16, line transitions, copy behavior,
indentation and language data.

Regenerate the fixture table by passing the pinned `mode/haxe.js` and
`@codemirror/streamparser@6.0.0`'s `dist/index.js` to
`generate_fixtures.mjs` with Node. Write stdout to `haxe_fixtures.ml` and
format it with OCamlFormat 0.29.0.
