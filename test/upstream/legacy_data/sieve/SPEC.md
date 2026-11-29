# Sieve legacy mode

The reference export is `sieve` from `@codemirror/legacy-modes@6.5.5`
([cee55a6909d5497a48960d19ed7d53ce8e5d59a7](https://code.haverbeke.berlin/codemirror/legacy-modes/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7)).
The upstream stream and default callbacks come from
`@codemirror/language@6.13.1`.

## Token callbacks

- Consume ECMAScript whitespace first in every mode. Token spans count UTF-16
  code units. Unstyled tokens still have observable boundaries.
- Recognize lower-case keywords and atoms, ASCII numbers with at most one
  optional size suffix, colon tags, punctuation, hash comments, and C-style
  comments. Identifier continuations use the upstream ASCII word class.
- A C-style comment continues until the first `*/`. Delimiter recognition
  restarts on each token invocation, so `*` at one line end and `/` at the next
  line start do not close the comment.
- Quoted strings honor backslash escaping. A missing closing quote retains
  string mode only when the final backslash is unescaped. The next invocation
  starts with a clear escape flag.
- The exact `text:` word enters the multiline string tokenizer. At column zero
  it consumes one code unit and a lone dot exits. Away from column zero it
  consumes the rest of the line, with a leading hash styled as a comment.
  Whitespace takes precedence, so an indented or trailing-space dot stays in
  the string. A blank line makes no state change.

## Indentation and metadata

- Opening parentheses add two indentation levels, and opening braces add one.
  A closing parenthesis removes two levels, and a closing brace removes one,
  regardless of opening delimiter type. Clamp at zero. Only a closing brace
  in the first code unit of the pending text reduces the reported indent.
  Multiply by the current indent unit and ignore the start state's base indent.
- The name is `sieve`, and equal adjacent styles merge by default. The only
  language data entry is `indentOnInput` with the ECMAScript pattern
  `/^\s*\}$/`. Electric-input and comment-token metadata are absent.
- State copies preserve the active tokenizer and indentation depth. Tokenizing
  either branch leaves the other branch unchanged.

The oracle generator captures token boundaries, post-line indentation, copy
behavior, and metadata from the pinned packages. The same fixture runs in the
native and Melange builds.
