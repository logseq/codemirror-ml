# LiveScript legacy mode

The reference is [`mode/livescript.js` at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`][upstream], also published in
`@codemirror/legacy-modes@6.5.5`. The single public export, `liveScript`,
becomes `Livescript.live_script` and keeps the parser name `"livescript"`.

- Apply the first matching rule of the current lexical state at the stream
  cursor. Preserve the ten states and their line-to-line continuations.
  The empty key rule changes the state and retries at the same cursor within
  the same callback. When no rule matches, consume one UTF-16 code unit and
  return `error`. Keep the upstream token boundaries and space-separated
  style modifiers, including `content` on whitespace.
- Preserve delimiter priority, the keyword lookahead for properties and
  hyphenated identifiers, and the ordering of the dot rule before numbers.
  Backticks and regex interpolations keep the upstream tokenization rules.
- Indent from the line indentation and UTF-16 text of the last consuming
  token. The pinned suffix pattern adds exactly two columns even if the editor
  uses a different indent unit. Following text does not influence the result.
  A blank line call leaves state intact. Parser copies may share immutable
  values but can advance and update indentation independently.
- The parser supplies no language data, electric-input rule, or blank-line
  callback upstream. Use the stream runtime defaults, including token merging.
- Keep rule compilation at module initialization and use the shared prepared
  UTF-16 regexp input per line. Reuse a failed heregex closing-delimiter
  search for subsequent tokens in the same line segment. A saved state keeps
  at most the last token text, without retaining a longer backing line.

Run one stream-boundary parity suite on native OCaml and Node via Melange.
Record spans, styles, indentation, and copied-state transitions from the
pinned tokenizer. Validate metadata and cover each rule family, multiline
state, astral and isolated UTF-16 units, and ECMAScript line terminators.

The fixtures use the `StringStream` re-export of
`@codemirror/language@6.13.1` with a tab size of four and an indent unit of
seven. After recording each token's end, style, and indentation, set
`stream.start` to `stream.pos`. The copied-state traces branch from the same
prefix using the upstream driver's default shallow state copy.

[upstream]: https://code.haverbeke.berlin/codemirror/legacy-modes/src/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/livescript.js
