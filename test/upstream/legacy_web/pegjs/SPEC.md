# PEG.js legacy mode

Match `mode/pegjs.js` in Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`. The parser recognizes PEG
identifiers and labels, treats grammar strings as `property string`, and
maintains quote, block comment, and character class state across lines.
Character class termination can require a retry at the same position.

Delegate actions and initializer blocks to the shared JavaScript legacy mode.
Honor PEG lexical rules before delegation, and only update the brace depth for
unstyled JavaScript tokens. Reuse the embedded state across disjoint actions.
Follow the default upstream shallow copy, including shared embedded state.
Consume raw line separators inside a string or block comment. The upstream dot
fallback can otherwise loop indefinitely on malformed input.

Compare exact styles and UTF-16 boundaries from the pinned parser on both
backends. Verify state copy behavior and the absence of indentation and
language metadata.
