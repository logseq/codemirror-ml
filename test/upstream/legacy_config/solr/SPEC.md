# Solr legacy mode

This specification follows `@codemirror/legacy-modes` 6.5.5,
[`mode/solr.js` at cee55a6909d5497a48960d19ed7d53ce8e5d59a7](https://code.haverbeke.berlin/codemirror/legacy-modes/src/tag/6.5.5/mode/solr.js)
and its single declared export, `solr`. The OCaml export uses the shared
`Mode.t` callback contract with abstract state.

## Token boundaries and styles

- Offsets count UTF-16 code units. Handle text by code unit, including surrogate
  pairs and isolated surrogates.
- Each call eats a run of ECMAScript whitespace first and returns null style.
  This applies even when continuing a quoted string.
- In base state, a double quote starts a `string`. Scan through the first
  unescaped double quote or the end of the line. Each backslash toggles the
  escape status and every other code unit clears it. Continue on the next
  line only if the scan reached the end while escaped. Reset escape status
  when each scan starts, and preserve pending continuation across blank lines.
- The characters `| ! + - * ? ~ ^ &` return `operator`. A `|` or `&`
  consumes at most one immediately repeated character. Every other operator
  consumes one code unit.
- A word is a maximal run excluding ECMAScript whitespace, the operator
  characters, `: ( ) [ ] { } "` and backslash. Style it as `operator` for
  the exact case-sensitive words `OR`, `AND`, `NOT` and `TO`. Otherwise
  return `number` if ECMAScript `parseFloat(word).toString() === word`.
  Otherwise return `propertyName` if the next code unit is a colon, and
  `string` in all other cases. A single quote, slash or comma is a word
  character.
- The numeric rule accepts `NaN`, `Infinity`, `0` and canonical unsigned
  fixed-point spellings of binary64 values in the ECMAScript fixed notation
  range. Signs split tokens, which also splits every canonical exponential
  spelling. The canonical decimal is the shortest round-tripping one, with
  the closest decimal preferred and even coefficient breaking an exact tie.
  Leading zeroes, decimal points with missing digits and redundant fractional
  zeroes fail the comparison. Numeric and operator tests precede the colon
  check.
- Each base-state colon, bracket, parenthesis, brace or backslash consumes a
  single code unit with null style. The mode never returns an empty style.
  A direct call at end of line yields `string` without consuming input,
  and clears pending quote continuation. Normal drivers stop at end of line.

## Callback defaults

- `name` is `solr`. State starts in base mode regardless of indent width.
  The default upstream shallow copy yields an independently mutable cursor
  state with the same continuation. Blank lines leave that state unchanged.
- Upstream supplies no language data, comment tokens, electric behavior,
  indentation hook or token-merging override. The shared defaults yield
  absent metadata, an unhandled indent query and enabled token merging.

## Verification

The pinned package has no Solr test files. Derive fixtures from the published
Solr tokenizer and the pinned `StringStream`, comparing each raw token's
starting offset, ending offset and nullable style. Check the shared defaults,
state copies and quote continuation at line and end-of-line boundaries on
both native OCaml and Melange. Scanning must remain linear over the consumed
code units. Numeric matching should inspect only bounded candidates and leave
arbitrary token text in its original UTF-16 representation.
