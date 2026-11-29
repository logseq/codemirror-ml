# Simple mode and its dependent legacy modes

The reference is Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. Supplementary fixtures observe
individual tokenizer calls through Streamparser 6.0.0 at
`9419d08a7c8559151f73545425e1953fb1d2e0f8`.

The Simple Mode factory accepts a required start rule list, named auxiliary
states, typed metadata, and ordered rules. A rule may return a literal style,
split captures into styles, or calculate a style from the lossless UTF-16
match. Only the ECMAScript ignore-case and Unicode flags survive normalization.
Transitions apply before indent changes and style dispatch. Capture lengths
determine cursor movement, including empty and unmatched groups. Subsequent
captures use the rule's declared styles. A copied state shares an already
allocated pending capture queue, as in the reference. Its mode stack and
indentation updates are independent. Compatible pinned expressions use sticky
matching against one prepared input per line. Expressions that inspect the
left edge of the remaining suffix retain exact suffix matching.

Indentation uses recorded line indentation plus the stream's indent unit and
scans matching line-start dedents in the current state. It is unavailable in
excluded states and when the mode has no indent or dedent rules. The pinned
implementation keeps the same rule list while scanning consecutive dedents.
Metadata and token merging are observable independently of token spans.

Rust covers grouped definitions, macro names, literals, multiline strings
and comments, punctuation-based indentation, and closing-brace metadata.
Factor covers vocabulary, stack declarations and all three string states.
NSIS covers directive rule precedence, case folding, command options,
comments, nested indentation and electric metadata. WAST covers the pinned
opcode families, names, literals, comments and parenthesis indentation.
Dockerfile covers start-of-line instructions, argument continuation,
quoted arguments, JSON arrays, aliases, and exposed ports. Raw token fixtures
retain UTF-16 spans, null styles, and zero-width transitions. Native and
Melange execute the same cases.
