# PowerShell legacy mode parity

The oracle is `mode/powershell.js` from
`@codemirror/legacy-modes` 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. The single export, `powerShell`,
maps to `Powershell.power_shell` and advertises the name `powershell`.

- At the start of each base token, consume whitespace without a style and
  count bare parentheses. Then try keywords, numbers, operators, builtins,
  punctuation and identifiers in order. Preserve each pattern's original
  boundary and case behavior. Report unknown input one UTF-16 code unit at a
  time.
- Preserve line comments and block comments, including block-comment state
  across lines. A closing block marker must appear within one line.
- Treat doubled quote characters as escapes inside their respective quoted
  strings, and backticks as escapes inside double-quoted strings. Unclosed
  ordinary strings return `error` at end of line. Keep braced variables active
  across lines and support scoped variables and splatting.
- Open a here-string only when its opening quote occurs at end of line.
  Close it only when its matching quote and at sign occur at the start of a
  line. Interpolation runs in double-quoted ordinary strings and double-quoted
  here-strings. Preserve the callback that changes tokenizer at an interpolation
  marker without consuming input, and resume the right string after a variable
  or a nested expression.
- State copies preserve pending string returns and parenthesis depth while
  permitting the original and the copy to advance independently. Blank lines
  are a no-op and the default stream driver merges equal adjacent styles.
- Language metadata provides line comments (`#`) and block comments
  (`<#` and `#>`). The upstream mode provides neither an indentation
  callback nor electric input metadata.

The same fixtures run as native OCaml and as Melange-generated JavaScript
under Node. Token snapshots use raw callback boundaries and UTF-16 positions,
including callbacks that move no input. The pinned mode has no dedicated
upstream tests.
