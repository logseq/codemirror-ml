# Tiki stream mode specification

The behavior reference is [CodeMirror Legacy Modes 6.5.5, mode/tiki.js](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/tiki.js).
Use the published `@codemirror/legacy-modes@6.5.5` callback and the
`@codemirror/streamparser@6.0.0` StringStream to derive expectations. The
legacy package has no upstream test files.

## Public contract

- Export `Tiki.tiki` with abstract state, name `tiki`, the default merge
  behavior, no language metadata or electric configuration, and no blank-line
  transition. Plain text and initial whitespace return null. Every styled
  result is a nonempty string. Line offsets count individual UTF-16 code units.
- A copy starts with the same active tokenizer and can advance independently.
  This covers copies made during persistent blocks, a plugin, and both forms
  of an attribute value.
- The indentation callback returns zero for every reachable state and every
  indent width. Upstream sets the private type marker only for equals. Its
  plugin open and close continuations therefore never run. Attribute strings
  create contexts whose start-of-line field is unset, so the indent callback
  skips them even when its text starts with `{/`. The port can omit the
  unreachable continuations and their unobservable context bookkeeping.

## Tokens and transitions

- At every callback, consume leading ECMAScript whitespace first, preserving
  the active tokenizer. In the text tokenizer, `!` styles the entire line
  as `header string` and `*`, `#` or `+` style it as
  `tw-listitem bracket`. These prefixes require cursor position zero.
- Inline spans consume through their first terminator or end of line and
  return to text in either case. The pairs and styles are `__` / `__`
  (`strong`), `''` / `''` (`em`), `((` / `))` (`link`),
  `[` / `]` (`url`), `-=` / `=-` (`header string`),
  `--` / `--` (`error tw-deleted`), and `===` / `===`
  (`tw-underline`).
- Persistent blocks use `||` / `||` and `::` / `::` (`comment`),
  `^` / `^` (`tw-box`), and `~np~` / `~/np~` (`meta`). They
  remain active across lines until the first full matching terminator.
- A plugin opener consumes `{`, an immediately following optional slash,
  whitespace, then a name until whitespace or a unit in `="'/?(}`.
  Return `tag` and enter plugin mode. In plugin mode, leading `}` closes
  the plugin as `tag`, and leading `(` or `)` returns `bracket`.
  Other units start a `keyword` run whose remainder stops before whitespace
  or a unit in `="'/?`. The run may swallow parentheses and a closing
  brace when those appear after its first unit.
- Equals returns `operator`, consumes an immediately following optional
  `>`, and enters the unquoted value tokenizer unless the next unit is a
  quote. Either quote in plugin mode starts a `string` whose only
  terminator is the same quote, even after a backslash. Unquoted `string`
  ends after consuming a literal ASCII space or comma or when its next unit
  is ASCII space, `)`, or `}`. The first unit of a closing-looking value
  is consumed before that lookahead. Both forms persist across lines if the
  terminating condition is absent. At end of line, a direct callback
  consumes no units and emits the current tokenizer's style, or null in text.

## Callback evidence

Use one shared OCaml parity suite for native and Melange under Node. Assert
per-call UTF-16 end offsets and nullable styles against results from the
pinned callbacks, preserving adjacent tokens of the same style as separate
observations. Cover delimiter matches, overlaps, incomplete delimiters,
multiline and empty lines, start-of-line forms, all plugin exclusions and
attribute transitions, ECMAScript whitespace versus literal ASCII unquoted
boundaries, NUL, surrogate pairs and isolated surrogates. Check copies with
divergent continuations and query indentation before and after strings and
plugin forms. Use long repetitive input to exercise bounded per-unit scanning
with early delimiters and with a missing terminator.

Test decision: KEEP one callback contract suite. The stable contract is
upstream token offsets, styles, metadata, indentation and state isolation.
The concrete risk is swallowing delimiters or losing state at a line or
checkpoint boundary when translating stream operations. The existing
Streamparser and StreamLanguage suites cover the driver and have no Tiki
fixtures. Source inspection and a one-time probe establish expectations but
cannot guard future regressions. The mode callback is the lowest stable
boundary, and the same suite can run on both supported backends.
