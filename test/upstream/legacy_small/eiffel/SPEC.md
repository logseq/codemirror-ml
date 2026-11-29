# Eiffel legacy mode parity

The oracle is the `eiffel` export of `@codemirror/legacy-modes@6.5.5`
(`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`). Use the upstream
`@codemirror/streamparser@6.0.0` for the cursor and
`@codemirror/language@6.13.1` for default parser hooks.

- Export a mode named `eiffel`. Publish `--` as the line-comment marker.
  Default indentation returns no result, blank lines preserve state, and
  token merging is enabled. The mode has no electric-input metadata.
- Consume ECMAScript whitespace without a style and emit one unstyled token
  per other unmatched UTF-16 code unit. Preserve unpaired surrogates and
  offsets inside supplementary characters.
- Use case-sensitive keyword matching before uppercase tags and numeric
  classification. Word and number tokens each consume one optional `?` or
  `!`, which can prevent classification as a keyword or number. The first
  digit selects a narrower character set for the remaining token. Preserve
  the original binary, octal, hexadecimal, decimal and integer recognition,
  including the two independently anchored decimal alternatives.
- At a token boundary, `--` consumes the rest of the line and `:=` consumes
  exactly two units. Otherwise consume runs of operator characters as a unit,
  including any `--` already inside such a run.
- A matching quote ends a string unless escaped by an odd run of percent signs.
  Either quote can open multiline state. Escape parity resets at each line.
  Copies of a suspended state can resume and close independently.

Record styles, UTF-16 spans and callback results from these published packages
in Node. Run the same OCaml contract suite in native Dune tests and through
Melange in Node.
