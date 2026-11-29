# Perl legacy mode behavior

The reference is `mode/perl.js` in `@codemirror/legacy-modes` 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. Its sole export is `perl`.

- Match raw token spans and styles at UTF-16 code-unit offsets. Preserve
  unstyled whitespace and punctuation, the ordered numeric alternatives,
  and the pinned lookup of keywords, operators and predefined variables.
- Quotes, backticks, quote-like forms, regex matches, substitutions, and
  transliterations carry their delimiters across lines. Escape tracking resets
  on each token call. For a two-part construct, the second part begins on the
  next non-whitespace token. Paired delimiters end at the first unescaped
  closer. Slash opens a regex only after `~` and optional whitespace.
- Unquoted and quoted heredocs and `=item` documentation consume to end of line
  through an exact, styled closing line. `__END__`, `__DATA__`, and `__C__`
  use the upstream NUL delimiter and retain the corresponding styles.
- Default state copying must allow divergent continuations from a checkpoint.
  There are no mode-specific blank-line, indentation, or electric callbacks.
  Token merging defaults to enabled. Typed language metadata supplies `#` as
  the line comment and `$` as the extra word character.

Fixtures use the pinned JavaScript callbacks with CodeMirror's `StringStream`.
The same fixture assertions run as native OCaml and under Node via Melange.
