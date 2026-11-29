# Cypher parity

This port follows `@codemirror/legacy-modes@6.5.5` (`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`).
The parity boundary is the callback record using a UTF-16 string stream. Token
styles, boundaries, and indentation come from Node running the pinned Cypher
mode with `@codemirror/streamparser@6.0.0`. Set `stream.start = stream.pos`
before each token call. Both OCaml runtimes use the same expectations.

- A quoted token consumes through the first matching delimiter, including a
  delimiter after a backslash. Without a match before an ECMAScript line
  terminator, the token consumes just the opening delimiter.
- Word matching uses ASCII case-insensitive spelling. A word followed by a
  colon takes the atom rule before keyword classification. Predicate and
  built-in lists take precedence over keywords. The word fixtures cover all
  187 distinct words in lower and upper case.
- The indentation context tracks opening brackets and patterns. Check
  first-line alignment, next-line indentation, and closing characters,
  including a mismatched closer and a period inside a pattern. There is no
  Cypher-specific language data, electric input, or blank-line callback.
- The copy oracle uses `StreamLanguage.define(cypher).streamParser` from
  `@codemirror/language@6.13.1` to obtain the default shallow copy. With tab
  size 4 and unit 2, tokenize `"{", "    item"`, then copy the state. Indent
  `"next"` on the original to get 6. Tokenize `" next"` in the copy, then
  indent `"next"` in both states to get 2. Only the top-level state is copied.
  Alignment changes in a shared pattern context remain visible across copies.
