# Groovy legacy mode

The reference is [Legacy Modes 6.5.5, mode/groovy.js][upstream] at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. The sole export is `groovy`.

- Return each upstream style and token boundary in UTF-16 code units.
  Recognize ASCII keywords, atoms, identifiers, labels, member properties,
  annotations, punctuation, arrows, and numbers. Keep the upstream operator
  character sets and the numeric word/dot run (for example, `1e-3` splits
  before the minus). Unknown code units follow the variable fallback.
- Preserve line and block comments, escaped delimiters, single and triple
  quotes, and slash strings selected by expression context. Double quotes
  support braced interpolation with nested braces and dotted variable
  dereferences. A closing interpolation brace is scanned by the enclosing
  string. The ordinary string scanner ends at line end when active, while a
  paused string can resume from interpolation on a later line. Triple-quoted
  strings and block comments can continue. A blank line has no callback side
  effects.
- Maintain delimiter and statement contexts for indentation, including inline
  alignment, automatic semicolon insertion, map labels, and closure arrows.
  Use the caller's indent unit and preserve tab-expanded columns. Return no
  indentation inside non-base scanners. The raw mode's copy callback matches
  upstream Language's default shallow copy. Each branch can replace its active
  scanner or context independently, and existing nodes share interpolation
  depth and context alignment. Branches can observe increments and decrements
  to the shared depth, alignment resolved on the same or following line, and
  alignment reset by a closure arrow.
- Expose comment delimiters, the bracket and quote list, and the
  `/^\s*[{}]$/` indentation-on-input trigger as typed metadata. Adjacent
  equal styles are merged by the driver by default.

Exercise token spans and styles, indentation, checkpoint continuations, and
metadata against cases derived from the pinned mode. Run the same OCaml
fixtures natively and under Node via Melange. The pinned package ships no
Groovy test suite.

[upstream]: https://code.haverbeke.berlin/codemirror/legacy-modes/src/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/groovy.js
