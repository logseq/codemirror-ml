# Visual Basic legacy mode

The only public export in [the pinned upstream
mode](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/vb.js)
is `vb`, a stream parser with private mutable state.

- Preserve token styles and boundaries in UTF-16 code units. Spaces and
  delimiters have no style. A single apostrophe starts a line comment.
  Recognize the upstream decimal, floating-point, octal, hexadecimal,
  imaginary, and long literal rules with their original suffix case and
  precedence. In particular, a leading zero can be an error, a final decimal
  period can be part of a number, and radix literals can consume only a prefix.
- Match ASCII identifiers and the case-insensitive keyword and word-operator
  patterns with their original word boundaries. A standalone period consumes
  one more base token and inherits only a variable style. Its second token
  still changes state. Unknown input consumes one code unit per error.
- A double quote ordinarily ends at the next double quote or the end of the
  line. Doubled quotes delimit adjacent string tokens. If the period rule
  consumes an opening quote, the delimiter is the full token prefix
  (`."`), which leaves the tokenizer in string state across lines.
- Track the opening keywords and brackets, the next opening keyword suppressed
  by `Do` on the same line, closing brackets, single closing
  keywords, and the two decrements for `End`. Indentation queries trim
  leading whitespace, subtract one level for a middle or closing keyword,
  and otherwise clamp negative indentation to zero. A query can return
  a negative result for a middle or closing keyword. State copies are
  independently mutable and preserve pending multiline string behavior.
- Expose the typed apostrophe comment, four bracket auto-close triggers, and
  ordered autocomplete entries, including the repeated `until`. Electric
  and indent-on-input metadata are absent.

The shared native and Melange test suite compares callback outputs against
fixtures taken from the pinned upstream mode and
[StringStream](https://code.haverbeke.berlin/codemirror/streamparser/src/commit/9419d08a7c8559151f73545425e1953fb1d2e0f8/src/stringstream.ts).
