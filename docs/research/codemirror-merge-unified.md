# Unified merge editor

This module follows [CodeMirror merge 6.13.0, src/unified.ts](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/unified.ts).

## State and commands

- Compare the editable side B with an immutable original side A. Initial
  strings split on LF or CRLF. A lone CR remains literal.
- Initialize chunks using the shared default scan limit unless the caller
  supplies a diff configuration. Incrementally apply the first original effect
  against the starting editor document, then apply editor changes against the
  resulting original. The original document field stores the last original
  replacement in a transaction, as in the pinned source.
- Accept or reject the first chunk containing the explicit position or the main
  selection head, including its last line end. Use the side's raw endpoint to
  decide whether to append a line break and clamp it when constructing edits.
  Accept uses the editor's output separator and default original-change input
  recognition. Reject uses LF for the source slice and the editor's configured
  separator for the input edit. Dispatch the respective `accept` and `revert`
  user events.

## Decorations

- Use the shared gutter, theme, and unchanged-line collapse. Publish a block
  widget before each changed chunk on side B, even for pure insertions or
  control-only blocks. Typed descriptions let the host render deletion lines,
  localized controls, optional custom controls, and expandable hidden lines.
- Highlight changed deleted ranges and optionally apply the active language
  parser with the host's registered class resolver. The pinned revision
  always uses 3000 UTF-16 units for the syntax cutoff and 2000 for the line
  cutoff, including when the caller supplies overrides.
- Match the pinned truncation threshold and its use of absolute original line
  bounds as fragment offsets. Bound the resulting offsets so the renderer can
  terminate for a fragment lying beyond those bounds. Generate the hidden
  lines on demand.
- Inline presentation requires equal line counts below ten, no LF in deleted
  spans, and a total deletion length below the original span minus two units
  per line. Insertions receive the changed-text mark, deletions become inline
  widgets, and changed lines and gutters use the inline classes.
- Reuse live deletion and inline widgets by shared relative changes across
  mapped edits. Resolve block contents against the current original on
  rendering, and retain only active chunk slots in the state field.

The pinned upstream registers text diff and chunk tests. Supplemental unified
tests exercise the production State and View contracts in both build modes.
