# Crystal legacy mode

The reference is `mode/crystal.js` in Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, using Streamparser
6.0.0. The single export, `crystal`, uses default token merging and
blank-line behavior.

- Compare token styles and end offsets in UTF-16 code units, including
  unstyled spans and intermediate callbacks that do not advance. Lexing
  order distinguishes comments, keywords, named arguments, member names,
  definitions, types, instance/class variables, annotations, symbols,
  numeric bases, operators and escapes. Preserve non-Unicode JavaScript
  regex semantics, including ASCII word boundaries on keyword prefixes,
  UTF-16 character literals, and the ordering of overlapping operators.
- Quoted strings, percent literals, regex literals and heredocs can span
  lines and enter macros or interpolation. Paired percent delimiters close
  on the first unescaped closing code unit. Heredocs close on a delimiter
  prefix after optional whitespace at the start of a line. Preserve the
  different escape and interpolation rules for non-embedding literals and
  quoted heredocs, and the character-literal regex's first-alternative
  treatment of backslash.
- Track nested delimiters, macro delimiters and keyword blocks
  independently. Expression keywords open blocks only after an operator
  or before any styled token. An exact preceding `abstract` suppresses a
  `def` block, and an exact `lib` block suppresses `fun` blocks.
  Comments and unstyled tokens leave the previous styled token intact.
  Indentation strips whitespace and optional macro markers and then
  dedents for closing punctuation or dedent keywords, including negative
  results. Copying a state preserves its pending lexical contexts and
  nesting without coupling subsequent parses.
- Expose the line comment marker `#` and the upstream suffix matcher as
  `indentOnInput`, with no separate electric-input override. The matcher
  accepts closing punctuation or `end`, `else`, `elsif`, `rescue`, and
  `ensure` at the absolute end, without a leading word-boundary requirement.
