# Sass parity specification

Reference: CodeMirror Legacy Modes 6.5.5, `mode/sass.js`, at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`.

- Export the indented Sass parser with private state and the pinned CSS
  keyword lists. Lowercase tokens before matching the original keyword keys.
- Preserve token rule ordering and boundaries for declarations, selectors,
  directives, identifiers, operators, units, comments, quoted strings, URLs,
  and nested interpolation. Retain changes of tokenizer that return a style
  without advancing the stream when the upstream parser does so.
- Preserve scope indentation, dedenting, cursor phases, and blank-line
  behavior. Copy mutable state independently while sharing immutable scope
  frames and tokenizer continuations. Preserve line and block comment data and
  the ordered CSS autocomplete list.
- Verify exact UTF-16 style spans and zero-width retries, line indentation,
  copy isolation, and metadata on native and Melange using canonical
  upstream-derived fixtures.
