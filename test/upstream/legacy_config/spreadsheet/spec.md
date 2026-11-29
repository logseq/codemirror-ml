# Spreadsheet legacy mode

Behavioral reference: `@codemirror/legacy-modes@6.5.5`,
[`mode/spreadsheet.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/blob/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/spreadsheet.js)
and its declaration at `cee55a6909d5497a48960d19ed7d53ce8e5d59a7`.
Use `@codemirror/streamparser@6.0.0` for the supplemental token fixtures.
The pin contains no spreadsheet test files.

## Callbacks

- Export `Spreadsheet.spreadsheet` with the name `spreadsheet`. State starts
  outside a quoted string or bracket character class. An abstract OCaml state
  tracks the active delimiter or class, and copying it isolates future token
  calls. Blank lines leave state intact.
- The upstream object supplies no language data, electric input, custom
  indentation, or token-merge override. Use the stream defaults, including
  merge enabled, and represent JavaScript `null` with `None`. There is no empty
  style.

## Tokens

- Opening single or double quotes starts a string. Consume up to and including
  the next unescaped matching quote, or to the line end. A backslash consumes
  one following UTF-16 code unit if present. The opposite quote is content.
  Continue unterminated strings on the next line. A trailing backslash consumes
  no code unit from that next line.
- Opening `[` yields a one-unit `bracket` and enters a class. Tokenize the
  contents as `operator`, including backslash escapes of one code unit matched
  by ECMAScript dot. A closing `]` exits the class before consuming the
  delimiter. An immediate `]` or a backslash that cannot escape produces a
  zero-width `operator` when no class content precedes it in that call. The
  driver's next call at the same offset runs outside the class. If scanning
  reaches end of line, class state persists.
- Outside a class or string, `:` is `operator`, `$` is `builtin`, and
  `.,;*-+^</=` are individual `atom` tokens. A backslash followed by a
  nonempty run of lowercase ASCII letters yields `string.special`; otherwise
  the backslash alone is `atom`.
- An ASCII digit run followed by an ASCII letter or underscore consumes the
  remaining ASCII word characters and returns `error`. Other digit runs are
  `number`. Identifiers start with an ASCII letter or underscore and continue
  over ASCII word characters. A following `(` or `.` produces `keyword`
  without consuming that punctuation. Other identifiers are `variable`.
- Outside the class and string states, `]`, parentheses, and braces are
  individual `bracket` tokens. Consume a run of ECMAScript whitespace or one
  otherwise unknown code unit as `None`. All offsets count UTF-16 code units,
  including lone surrogates. Scanning uses constant scratch space and avoids
  building per-token copies of the remaining line.

## Nonterminating upstream input

The upstream string loop can hang when its fallback regex starts on an
ECMAScript line terminator. U+2028 and U+2029 can occur within an editor line.
When this occurs, the OCaml tokenizer consumes the terminator as string
content and continues to the next unit. Preserve the dot restriction in
character class escapes, where a failed match turns off class state.

## Verification

Keep one shared native and Melange suite that checks the mode at the callback
boundary. Compare token positions and optional styles to pinned oracle
transcripts, including zero-width callbacks. Check the observable behavior
of state copies, blank lines, and callback defaults. Exercise the terminating
fallback separately.
