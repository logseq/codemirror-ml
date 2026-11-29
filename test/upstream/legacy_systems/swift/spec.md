# Swift legacy mode

The single public export is `swift` from Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. The callback tests use its raw
styles, UTF-16 spans, indentation, and metadata as the oracle.

- Base tokenization recognizes comments, directives, attributes, binary, octal,
  hexadecimal and decimal prefixes, properties, operators, punctuation and
  strings in upstream order. Identifiers use the upstream ASCII, positional
  dollar, and backtick rules. Types, atoms and keywords have priority over
  declaration names. Space, comments and unstyled input preserve the pending
  declaration flag. An unrecognized code unit advances one UTF-16 position.
- Nested block comments can span lines. Each closing marker ends the current
  token even if another block comment frame remains. Double- and single-quoted
  strings can interpolate expressions. Triple double quotes persist across
  lines. Escaping is local to a string callback, and interpolation only counts
  punctuation tokens whose entire span is one parenthesis. On an outer closing
  parenthesis, string scanning resumes at that parenthesis.
- Opening punctuation establishes hanging or unit indentation. End of line, a
  comment opener, or a closing bracket as the next non-space input selects unit
  indentation. Any closing bracket pops one context. The indentation callback
  tests the first code unit of the supplied text and uses the supplied unit.
- The default upstream state copy snapshots the outer fields and tokenizer
  stack. Copies share any active interpolation depth captured by an existing
  tokenizer closure, while later stack and bracket edits are independent.
  Blank lines use the default callback and style merging remains enabled.
- Language data exposes line and block comment delimiters, the six
  auto-closing bracket or quote forms, and an indentation-on-input pattern for
  a lone closer with optional leading ECMAScript whitespace.

The upstream package supplies no Swift test suite. Keep a deterministic
oracle-derived callback suite for native and Melange. See `swift_cases.ml`
for the observed cases.
