# Stylus legacy mode

The sole export is `Stylus.stylus`, a stream parser with abstract state. The
reference is CodeMirror Legacy Modes 6.5.5 at
[`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/stylus.js).
The published module and canonical source are byte-identical. The stream
callback fixtures use the published Stylus and Streamparser 6.0.0 packages.
Legacy Modes publishes no upstream tests.

## Callback contract

- Start in a block at indentation zero regardless of the initialization unit.
  Preserve upstream context stacking, including the transitions for nested
  parentheses, comments, line-final selectors and commas, reprocessing after
  pseudo and variable contexts, at-rules, keyframes and interpolation.
- Tokenize in source priority order. Cover UTF-16 offsets and advancement,
  whitespace, line and block comments, escaping and multiline strings, quoted
  and unquoted document functions, selectors, BEM and parent references,
  assignments, units, operators, unknown units and punctuation. Upstream
  returns null for unstyled tokens and does not emit an empty style. Keep the
  original token styles, including the dotted special-variable style. An
  unquoted document body resumed on a line beginning with the closing
  parenthesis can return a zero-width string before handing back to the base
  tokenizer.
- Preserve upstream word classification, including context-dependent HTML
  tags, attribute tests, property and value precedence, and keyword-table
  ordering. Tests check the complete autocomplete list with duplicates.
- Indent from current and previous context line data using the requested
  indentation unit. Test tabs and overridden stream indentation, selector
  continuations, property and assignment heuristics, and closer outdents.
  The upstream indentation check for context type `at` is unreachable since
  the tokenizer never creates that context.
- No blank-line callback or merge override is supplied, so a blank line is a
  no-op and adjacent equal styles merge in the stream driver. The language data
  contains both forms of comment delimiters and an indentation-on-input rule
  for a closing brace with optional leading whitespace. There is no separate
  electric-input setting.
- The upstream export supplies no custom copy callback. Language 6.13.1
  shallow-copies its top-level state, so a fork inherits its tokenizer and
  context and can observe writes to shared context line data or indentation.
  New context pointers and subsequent lexer switches are local to each fork.
  Tokenizing `"  .foo"` in a fresh fork changes the original state's
  indentation for `"@media"` from 0 to 2 with unit 2. The parse driver
  therefore cannot assume checkpoint isolation for this particular mode.

Cache line-wide lexical facts and the UTF-16 regexp subject for the current
line. Use compiled constants and match via explicit code-unit offsets. Keep
the line cache out of copies and store only the needed first-word information
in context records.

## Test decision

TEST DECISION: USER-REQUIRED

- Claim and stable project-owned contract: the public typed parser callbacks
  match the pinned upstream export on both backends.
- Concrete regression risk: a different lexical priority or context transition
  changes offsets, styles or indentation in later lines.
- Existing coverage searched: upstream release and repository Streamparser
  tests. Neither exercises Stylus callbacks.
- Cheaper evidence considered: source comparison checks names and constants,
  but misses observable effects across token calls, lines and state copies.
- Lowest stable boundary: one callback suite shared between native and
  Melange, with expected results derived from the pinned Node oracle.
- Planned retained tests: one table-driven suite. It replays multiline
  callback sequences and verifies full metadata and copy behavior.

The fixture entries pair each physical line with the ending UTF-16 offset and
style of every callback, including whitespace and zero-width callbacks.
Each entry also records the outcome of the common indentation queries after
that line. The oracle starts a fresh upstream state for each named sequence,
sets \`StringStream.start\` to \`pos\` before every callback, and evaluates
\`stylus.indent\` with the query's indentation unit.
