# Language folding core

Port the state and lookup behavior of CodeMirror Language 6.13.1
(`21a38068286652eceb17d8e02da88cbed52f8263`).
[Source](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/fold.ts)

- Expose typed UTF-16 ranges and fold and unfold effects. Both effect types
  map with right association at the start and left association at the end.
  Mapping discards a range whose endpoints meet or cross.
- Store non-inclusive replacement ranges in a persistent State range set.
  For a delete user event, clear folds strictly intersecting each changed span
  in the old document before mapping through the changes. Then handle exact
  unfold effects and queue fold additions, checking each addition against the
  current set. Apply the queue after processing the effects. Clear any fold
  strictly containing the main head of an explicit selection.
- The field's JSON representation is a flat array of alternating starts and
  ends in range-set traversal order, restricted to ranges touching the
  document. Decode in any order and reject malformed pairs, non-integer
  positions, and empty or reversed ranges. With the field absent, querying
  folded ranges returns the shared empty set.
- Ask fold-service facet providers in precedence order and return the first
  result. If needed, traverse the supplied Lezer tree's right-biased stack
  from the line end and use the outermost valid fold found by the upstream
  traversal. Ignore unfinished candidates within 50 UTF-16 units of a partial
  tree's frontier. Provide a typed node property and the delimiter-based
  helper, including its handling of a final error child.
- Share the implementation across Native and Melange. Use State range-set
  operations to reuse unchanged chunks and one shared value for folds.
  Placeholder widgets, view decorations, gutters, and commands belong to
  subsequent editor-host integration.

Port both cases from the pinned [upstream folding test][tests], preserving
their document, range endpoints, effect order, JSON field name, and expected
outputs.

[tests]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-fold.ts
