# Systems legacy modes

Behavior is pinned to CodeMirror Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. The published package and
Streamparser 6.0.0 provide the tokenizer oracle. Fixtures retain the exact
unstyled spans, UTF-16 offsets, indentation results, and metadata callbacks.
Run the same cases in native OCaml and in Node through Melange.

- **C-like.** Expose the configurable lexer and every named dialect. The
  tokenizer carries line indentation, previous token class, delimiter and
  statement contexts, and any active string, comment, preprocessor, or
  interpolation scanner. Dialect hooks run at their upstream precedence.
  Indentation depends on the context captured before the next line, including
  switch-body indentation, aligned arguments, and definition continuation.
  Preserve dialect completion order and the indentation-on-input predicates.
- **D.** Preserve the separate D keyword/builtin/atom sets, annotations,
  quoted and backtick strings, and both block comment forms. The upstream
  `/+ … +/` scanner closes on the first `+/`. Statement and delimiter
  frames determine alignment and closing indentation.
- **Go.** Preserve raw backtick strings, comment scanner, keyword and atom
  sets, numeric splitting (including the leading-zero and dot rules), and
  case/default contexts. The electric indentation predicate begins with
  exactly one whitespace code unit before its alternatives.

State snapshots share immutable context tails and copy mutable fields. Test
copies both during active lexical continuations and before indentation state
changes. Public metadata values use the shared typed keys.
