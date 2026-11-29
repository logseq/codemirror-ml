# CSS family parity specification

Reference: CodeMirror Legacy Modes 6.5.5, `mode/css.js`, at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`.

- Export `css`, `s_css`, `less`, `gss`, `mk_css`, and `keywords`.
  The factory accepts a typed configuration with replaceable keyword lists
  and token hooks. Keep the state abstract and expose tokenizer replacement
  for custom hooks. Represent raw style-only hook returns explicitly because
  the upstream factory retains the previous token type on that path.
- Retain the exact UTF-16 cursor boundaries and styles for selectors,
  properties, numbers, units, functions, strings, URL content, comparisons,
  escapes, variables, and unknown punctuation. Keep at-rule classification,
  case sensitivity, and restricted descriptors aligned with upstream.
- Preserve the separate lexer continuation and parser contexts. Snapshot the
  state by sharing immutable context frames and copying mutable fields.
  Preserve indentation of nested blocks, properties, interpolation,
  parenthesized rules, and malformed or incomplete input.
- Retain the ordered autocomplete list for all factory modes, line and block
  comment metadata, and the closing-brace indentation predicate.
- Drive the canonical tokenizer to derive exact spans, indentation and
  metadata. Exercise dialect-specific comments, nested properties and
  selectors, Less variables, SCSS interpolation, GSS components, custom
  configuration and hooks, malformed input, and copy isolation. Run the same
  fixtures on native and Melange.
- Scan code-unit ranges in place. Compile constant keyword indexes at
  construction and bound repeated function lookahead on malformed lines.
