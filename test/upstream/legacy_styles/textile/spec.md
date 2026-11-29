# Textile mode parity

The contract comes from the exported `textile` callbacks in CodeMirror Legacy
Modes 6.5.5, canonical revision
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. The published
`@codemirror/legacy-modes@6.5.5` and the `StringStream` from published
`@codemirror/streamparser@6.0.0` are the executable oracle.

## Callback contract

- Export `Textile.textile` with private state and the name `textile`.
  Provide fresh state, default shallow-copy semantics over the logical
  state, default token merging, and the blank-line callback. Upstream
  supplies no language data, electric input, or indentation callback.
- Each callback records its style and UTF-16 start/end, including real null
  styles and zero-width state transitions. Textile never returns an empty
  style. The caller retries zero-width transitions at the same position.
- Start of line resets the dispatch mode and the table-heading flag.
  Block markers and optional attributes take priority even inside disabled
  or spanning blocks. Check lists, pipe tables, link definitions,
  definition lists, and full-line HTML in that order when Textile is
  enabled. Preserve paragraph's null layout style and the exact block
  grouping and header level styles.
- Selectors, CSS, languages, alignment, padding, and table span attributes
  produce property-name tokens. Layout dots, including double dots after
  phrases, affect blank-line persistence. A blank clears all active phrase
  flags and header level, retaining only a spanning layout and its flag.
  A spanning heading after a blank consequently returns
  `heading heading-undefined`. Definition-list ends stop blank-line
  persistence without immediately clearing the list style.
- Respect list depth modulo three and table-specific text, separators, and
  attributes. A heading pipe sets the operator flag through the rest of the
  line. A plain cell separator does not clear it. Preserve the zero-width
  transition preceding a pipe and the table text handling of quotes,
  exclamation marks, equals signs, and angle brackets.
- Apply phrase modifiers in pinned order, retaining duplicate labels and
  layout/group styles. Toggle only under upstream ASCII word and ECMAScript
  whitespace boundary rules. A closer needs a preceding non-whitespace code
  unit. An opener requires a later qualifying closer in the current suffix.
  Cover overlaps, nesting, unsupported pairs, repeated hyphens, attribute
  transitions, footnote references, special characters, image links and
  optional title, inline and full-line HTML, links, and link definitions.
  Disabled layouts change style selection and layout dispatch while still
  allowing the inline callbacks to affect their reachable state.

## Verification

The pinned package ships no tests for this mode. Capture deterministic
callback traces with the pinned Node packages and assert those traces in a
shared OCaml test on native and on Melange under Node. This includes all block
types, phrase types, state transitions, priority and fallback paths, valid and
invalid boundaries, table edge cases, consecutive and blank lines, and
Unicode including supplementary characters and isolated surrogates. Fork
state before consuming a closer and before a blank to check that progress and
resets on one branch leave the other branch intact. Check the default parser
fields at the same callback boundary.

Compile constant patterns once. Work with UTF-16 directly in text runs and
single-code-unit checks. Reuse a prepared line across regular expressions and
reuse phrase lookahead results as the cursor advances in the same line
segment. Copy parser state independently of the line-local cache.
