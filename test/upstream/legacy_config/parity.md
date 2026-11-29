# CMake, DTD, WebIDL, and N-Triples stream parity

The reference is CodeMirror Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, using the Streamparser 6.0.0
cursor. Test raw token spans in UTF-16 units, including unstyled spans. Run
the same test executable logic under native OCaml and Melange with Node.
There are no test files in the upstream legacy modes package.

| Mode | Tokenization and state | Indentation and language data |
| --- | --- | --- |
| `cmake` | Preserve interpolation before string continuation, independently optional braces around variable names, optional space before command parentheses, string delimiter and backslash behavior, and single-digit fallback. Copy pending string state across lines. | Default indentation, no language data. |
| `dtd` | Preserve SGML comments, declaration and quote continuation, punctuation precedence, declaration depth, and the module-wide last token type used by the indent callback. XML declaration bodies leave that last type untouched. Copy depth and tokenizer state independently. | Preserve the depth adjustments for `]` and `>`, including negative values. Provide the pinned `indentOnInput` expression. |
| `webIDL` (`web_idl`) | Preserve case-sensitive word classes and definition flags, integer-before-float priority, raw double-quoted strings, multiline comments, and context-sensitive type highlighting. Copy the comment and definition state and the relevant last styled token. | Default indentation. Publish the complete ordered autocomplete list. |
| `ntriples` | Preserve URI fragments, blank node delimiters, language and datatype suffixes, and malformed input. Location transitions remain typed and copies have independent locations. The upstream append-only text histories are private and unused by all callbacks. | Default indentation, no language data. |

The fixtures cover token-boundary precedence, line continuation, state copying,
non-ASCII text, indentation, and language metadata where exposed. The upstream
DTD type slot is shared across separately started states and copied states, so
tests use explicit token events before asserting its effect on indentation.
