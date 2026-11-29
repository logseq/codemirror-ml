# Merge decoration module specification

The reference is CodeMirror Merge 6.13.0
[`src/deco.ts`](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/deco.ts).
The module uses the shared State and View packages on native OCaml and Melange.

## Changed chunks

Rebuild the view plugin's decorations and optional gutter markers when the
document, viewport, chunk identity, or merge config identity changes. Visit
chunks intersecting the half-open viewport and give the configured override
first opportunity to emit a whole chunk. For each changed line on side A or B,
provide a line class and semantic deletion or insertion markup, respectively.
When intra-line highlighting is enabled, split each relative UTF-16 changed
range at structural line breaks. Apply gutter markers at changed line starts
when configured. Preserve the final line boundary used by Chunk, including
the sentinel end position one past the document.

## Split alignment

Represent spacers as comparable block widgets with estimated heights and keep
their sets in a state field. Map existing spacers through edits and accept a
replacement set by effect. Align the two editors at document tops, starts of
unchanged stretches, a viewport sync point inside long unchanged stretches,
and document ends. Subtract the contributions of spacers already present and
preserve the upstream measurement tolerances and dispatch suppression.

## Unchanged ranges

On initialization, collapse sufficiently long unchanged intervals after
accounting for the margin near each changed chunk. Store collapses as block
replacements with a typed line count and the upstream 27-pixel height estimate.
Map them through edits and drop collapses touched by newly computed chunks.
An expansion effect removes the collapse starting at its mapped position.
User activation expands the corresponding range in the sibling editor using
the nearest preceding chunk boundaries. Sibling lookup returns the editors in
A/B order. Hosts use the typed widget data to render and activate collapses
and to render spacers.

## Verification

Supplement the pinned upstream chunk/diff tests with deterministic editor
scenarios covering viewport and config invalidation, UTF-16 marks and gutters,
collapse mapping and sibling expansion, and measured spacer geometry. Run the
same scenarios against native OCaml and Melange.
