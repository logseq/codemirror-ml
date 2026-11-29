# CodeMirror language indentation with EditorState

The parity target is `@codemirror/language` 6.13.1,
[src/indent.ts](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/indent.ts).
The shared OCaml module uses CodeMirror State and Lezer Common on both native
and Melange. Positions are UTF-16 offsets. Results are logical columns.

## State integration

- The highest-precedence `indent_unit` facet entry wins. The default is two
  spaces. Validate the winning string during state configuration, accepting a
  nonempty repetition of one ECMAScript whitespace character. The existing
  standalone `resolve_unit`, `get_indent_unit`, and `indent_string` stay
  available. State helpers read the facet and the state's tab size.
- `indent_service` collects callbacks in extension precedence order. A callback
  can defer, request the preceding line's indentation, or return a column.
  A non-deferred decision ends the search, including inheritance and column
  zero. Only a fully deferred request evaluates the optional tree supplier.
  An absent supplier has upstream's empty-tree semantics.
- An indentation context exposes the state, unit, biased lines, tab and
  grapheme-aware columns, and up to 100 code units of following text.
  A simulated break splits the relevant physical line. A double break exposes
  an empty line at that position. Column helpers apply a caller's per-line
  indentation overrides relative to the original leading whitespace.

## Syntax strategies

- Use Lezer Common's position stack, including overlapping mounted trees, and
  prepend unfinished nodes selected by the left-biased lookup. A request past
  the published tree's end returns no indentation.
- Dispatch through the typed `indent_node_prop`. A strategy may return no
  definitive indentation or explicitly continue through the remaining stack.
  An opening child with the Lezer `closed_by` property enables delimiter
  inference. The root fallback is column zero.
- Compute base indentation at the node's reference line. If a nonancestor
  covers that line's start, retry from the covering node's line. Delimited
  indentation aligns with content after the opening token when eligible and
  otherwise offsets the base by the configured number of units. Closing
  tokens align with the opening column or the base. An inferred closing token
  is ignored at a simulated double break.
- Flat indentation returns the base. Continued indentation adds configured
  units unless its optional predicate matches the following text. An OCaml
  predicate may capture a compiled expression and its matching state. Closing
  strings and predicate inputs use the same UTF-16 type as the document.

## Range indentation

Compute changes in original document coordinates for each line from the line
containing the range start through the line containing its end, inclusive.
Record changed columns as context overrides so later lines observe earlier
indentation decisions. When indentation is determined, normalize blank lines
to zero and replace only differing whitespace prefixes. Leave inherited lines
as they are. Reuse one lazily obtained tree across the range.

The language module can supply its published tree through a closure, so
Indent can be built independently of Language and parser scheduling. Wiring
the language-data `indentOnInput` transaction filter belongs to the Language
integration.

## Verification

Port both indentation cases from
[test/test-syntax.ts](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts)
through real EditorState creation. Supplement them with pure integration cases
for service precedence and fallback, biased and simulated lines, mounted and
unfinished syntax, delimiter strategies, and cumulative range changes.
