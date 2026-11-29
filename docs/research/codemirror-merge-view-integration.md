# Production CodeMirror Merge views

Behavior follows `@codemirror/merge` 6.13.0 at
`d206cc871bf9f8bdaaa46e1030265da8bce468b5`. The shared libraries run in
native OCaml and Melange. Browser mounts use the retained EditorView renderer.

## Shared merge state and decorations

`Merge_state` owns the typed side, configuration, chunk field, computation
facet, navigation and sibling lookup. An absent chunk field or an
uninitialized field is distinguishable from an initialized empty comparison.
Process explicit chunk effects in order before invoking compute providers.
Navigation uses the raw chunk boundaries, emits `select.byChunk`, wraps,
and sends a scroll-into-view range with the original direction.

`Merge_deco` supplies viewport-scoped line and character decorations and
gutter markers. Mark slices use UTF-16 positions. Optional overrides
can supply inline decorations. Unchanged folds initialize from chunks,
map through edits, and disappear when touched by a changed chunk. A widget
click expands both sides of a split range. A programmatic effect expands
only the addressed editor.

`Merge_widget` describes typed host content for deleted text, unchanged
controls and spacers. Widgets carry optional mouse-down and click actions
addressed by the current editor position. Hosts obtain the description
from `Decoration.Widget.t`. The retained renderer owns mounted widget
lifetimes and receives UTF-16 text directly.

## Unified and split views

`Unified` tracks the original document with a State field. Process the
first original effect when updating the chunks and retain the last original
effect in the field, following the pinned source. When both documents
change, update A against old B and then update B. Accept modifies A,
and reject applies a single B change. Both use bounded hit testing and
preserve the pinned line break and user event behavior.

Unified deleted blocks retain their widget identity with the chunk's
relative changes. They support inline deletion, translated controls,
blank lines, and the pinned 3,000-unit syntax and 2,000-line truncation
thresholds. Report any missing parser or host behavior in coverage.

`Merge_view` coordinates two independently configured editors. Use one
composed description for each editor transaction batch, incrementally
update the edited side, and install one shared chunk list in both
editors. Keep A/B identity independent of presentation order.
Reconfiguration can retain, replace, or clear optional controls and diff
configuration. Revert copies the matching source lines with the source
line separator and emits `revert`. Measure unchanged regions and viewport
alignment through host geometry, coalesce frame callbacks, and cancel
scheduled work on destruction.

## Verification

The pinned release registers 19 diff tests and 12 chunk tests. It registers
zero unified, split, or browser merge tests. Run the 31 existing pins on
both runtimes and add source-derived fixtures for the newly available
behavior, with browser checks for retained rendering and controls.
Use the machine-readable coverage manifest to distinguish pinned tests,
source-derived contracts and unresolved host behavior.

Run the repository build, the Native and Melange suites, the Merge
performance targets, and the browser alias when a browser mount is ready.
Localized edits use the existing chunk update functions and reuse
unaffected chunks. Preserve viewport-limited decoration and avoid
materializing long lines when only line bounds are needed.
