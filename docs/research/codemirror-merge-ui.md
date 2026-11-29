# Merge editor integration

The reference is CodeMirror Merge 6.13.0 at
`d206cc871bf9f8bdaaa46e1030265da8bce468b5`. Its two executable test
files register 19 diff cases and 12 chunk cases. The pinned tree contains
no Merge browser suite. Exercise UI behavior with supplemental State,
EditorView, and host cases; keep those counts separate from the upstream
case ledger.

## Shared editor implementation

- `Merge` mirrors `merge.ts`. Store a shared, ordered chunk snapshot in a
  State field. A configuration facet identifies A or B and supplies sibling
  lookup and decoration options. A separate facet updates chunks on unified
  transactions. Navigation uses the main selection head, wraps at either end,
  preserves the single-current-chunk no-op, announces `select.byChunk`, and
  requests scrolling from the destination end back to its start.
- `Deco` mirrors `deco.ts`. A retained view plugin marks the changed lines
  and inline spans inside chunks intersecting the viewport, with optional
  gutter markers and per-chunk overrides. Reuse the plugin result on
  selection-only updates. A State field owns each pane's persistent spacer
  decorations. Spacers align the document tops, unchanged ranges, viewports
  inside large unchanged ranges, and document bottoms using measured line
  blocks. Collapsed unchanged ranges are installed at configuration time,
  mapped across edits, removed when touching changed chunks, and expanded
  on both panes when the widget is activated.
- `Unified` mirrors `unified.ts`. Initialize the original with the upstream
  LF/CRLF splitting rules, track original updates through a typed effect,
  and update the two sides in order in a combined transaction. Deleted
  content is a block widget above the changed lines. Describe controls,
  localized labels, fragment syntax classes, shortened blocks, and inline
  deletions as typed widget content for host rendering. Preserve the
  pinned inline heuristic and line/UTF-16 boundaries. Accept edits the
  original; reject edits the live document using the upstream revert
  annotation. Both no-op when no chunk covers the position.
- `Mergeview` mirrors `mergeview.ts`. Create two regular EditorViews, append
  initialized merge fields and extensions, and return the same ordered
  chunk snapshot on both sides. Compose a dispatch batch before updating
  one side incrementally and publishing its chunks to both panes. Support
  changing orientation, revert direction and controls, highlight, gutter,
  collapse, and diff configuration. Revert copies a line-aware slice to
  the opposite editor with the `revert` user event. Compute visible revert
  buttons and alignment in coalesced host frames and cancel on destroy.
- `Theme` carries the pinned common CSS rules. The browser host mounts the
  panes in one scrolling container, renders typed Merge widgets and gutter
  marks, and routes controls through shared commands. The native host uses
  the same editor configuration, measured spacing, and typed descriptions
  to integrate with a toolkit. Host geometry, event capture, and container
  mounting stay outside the shared computation.

## Contracts and performance

Editor positions and copied text stay in UTF-16 code units, including
surrogates and the raw chunk end's sentinel one unit after EOF. Use State
rope slices and preserve the input editor's line-break rules where
upstream uses them. Do not flatten either whole document after a local
edit. Keep unaffected chunk and widget identities where possible, bound
the decoration work to visible data, and invalidate only for the same
classes of editor updates as upstream. The split panes share one ordered
chunk snapshot for each edit batch. A host can schedule measurements
without allocating new decoration sets when geometry is unchanged.

## Verification

Run the existing 31 upstream cases on native and Melange/Node. Add
deterministic cross-runtime cases for navigation, viewport decorations,
gutter state, collapse/expand, split batch dispatch, reconfiguration,
revert, measured spacers, unified original and editor edits, action
boundaries, inline deletions, widget reuse, and UTF-16. Measure an edit in
a large document using a diff override to record the recomputed window.
Exercise browser-only rendering or interactions where the host harness can
run them, and explicitly record any blocked host scenarios. Update the
machine-readable coverage and the parity matrix to reflect actual results.
