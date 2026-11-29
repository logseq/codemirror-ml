# Nginx legacy mode parity

The reference is [mode/nginx.js at cee55a6909d5](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/nginx.js),
published as `@codemirror/legacy-modes@6.5.5`. The pinned module has one
export, `nginx`, and no upstream test files. The OCaml module exposes the
same named parser with an abstract state on native and Melange.

## Tokens

- Streams operate on UTF-16 code units. ECMAScript whitespace takes
  precedence in every tokenizer, produces a null style, and leaves state
  unchanged. Blank lines likewise leave state unchanged. The shared OCaml
  callback represents both JavaScript null and undefined with `None`.
  There are no empty style strings, custom token tables, or merge overrides.
- Scan the initial ASCII word run (including `$`) before selecting a
  directive. Ordinary directives use `keyword`. Block and important
  directives use `controlKeyword`. Match complete keys with exact case,
  including the upstream table's unreachable key containing `@`.
- For other words the scanner consumes the next available code unit and
  interprets it in the same token. A separator immediately after an unknown
  name can therefore drive context changes, open a quote or comment, or
  become part of a variable. The initial word scan consumes ASCII digits,
  making the standalone numeric branch unreachable. Fallback variables
  become `tag` at the root and in a media block, and `number` within a rule.
- Preserve the exact styles and spans for at-rules, comparison and select
  operators, punctuation, the exclamation modifier, strings, hash comments,
  C comments, and SGML comments. A plain `=` consumes input with undefined style.
  Only a complete `@media` token has a stack transition. Match the upstream
  ASCII word and escape rules for at-rules, exclamation modifiers, and fallback
  variables. The hash syntax is a line comment in all contexts, and the
  upstream rule-context rewrite to `atom` is unreachable.
- C comments end at the first `*/` and SGML comments at the first `-->`,
  allowing a longer hyphen run as well. Partial closing delimiters reset at
  each token invocation. Quotes of either kind honor backslash escape parity.
  An unterminated string continues across a line boundary only when the scan
  ends with a pending escape; the next invocation begins with a fresh
  escape flag.

## State and indentation

- Start in the base tokenizer with an empty stack and base indentation zero.
  Preserve the upstream order: compute the style from the previous top
  context, pop a rule on braces or a semicolon, then apply the opening-brace,
  closing-brace, media, or ordinary-in-block transition. A comment directly
  inside a block does not start a rule. An opening brace replaces a pending
  media frame with a media block. A closing brace on an empty stack is valid.
- Indentation is stack depth times the supplied unit. If the very first code
  unit of the supplied text is `}`, subtract two levels when in a rule or
  one level otherwise. Preserve negative results. The editor-facing
  indentation-on-input callback separately matches `/^\s*\}$/`, including
  ECMAScript whitespace before the brace. There is no explicit electric-input
  property or other language metadata.
- Copies preserve tokenizer and stack state and can be advanced independently.
  Immutable stack frames can be shared with constant-time copies and
  indentation queries. Scan directly on UTF-16 with work proportional to the
  consumed input and bound keyword lookup to the maximum directive length.

The parity cases use the pinned npm mode with `@codemirror/streamparser@6.0.0`
as the reference for exact token endpoints and styles, indentation at line
boundaries, state-copy forks, callback defaults, and the indentation-on-input
predicate. Both Dune targets run the same assertions without installing npm
packages.
