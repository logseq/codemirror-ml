# Unified merge view

The reference is `@codemirror/merge` 6.13.0 at
`d206cc871bf9f8bdaaa46e1030265da8bce468b5`. Its unified extension uses
one editable view on side B and keeps the immutable original document in
a State field on side A.

## State and commands

- Accept a State document or a UTF-16 string as the original. Split plain
  strings on LF and CRLF, preserving lone CR code units as literal text.
- Build initial chunks with the merge scan limit of 500 unless given another
  diff configuration. On an original-document effect, update side A against
  the starting editor document. On an editor change in the same transaction,
  update side B against the resulting original document. Use the existing
  incremental chunk APIs and preserve chunk identity on unrelated transactions.
- Expose the original document, its typed update effect, and a helper that
  applies a change set to produce that effect. Accept and reject target the
  first chunk containing the cursor head or explicit position, including its
  end. Accept slices with the editor's line break and creates the original
  change set with default separator recognition. Reject creates a change
  through the editable state's separator. Respect the EOF sentinel and
  annotate the transactions as `accept` and `revert` respectively.

## Presentation

- Enable changed-text highlighting, gutter marks and merge controls by
  default. Expose custom accept and reject controls through typed merge-widget
  nodes and mapped-position actions. Localize the default controls and the
  long-deletion expander through State phrases.
- Place a block widget before each changed side B line, including at EOF or
  when the widget renders only the controls. Render deleted text as lines
  including empty lines, with changed text spans and optional language
  highlighting. Resolve language styles to host class names through a typed
  callback. Use the pinned effective limits of 3000 UTF-16 units for syntax
  and 2000 lines for truncation, including when the caller supplies different
  values. The syntax limit measures the raw chunk span and leaves deleted
  text visible when exceeded. Truncation begins when the first and last
  line numbers differ by more than 2000, keeping 1000 lines on each side.
  Place the visible head and tail using the original document's line
  positions. The pinned implementation applies absolute bounds to a
  fragment, shifting the split when the deletion starts after position zero.
  Keep its expander label calculation and build the hidden middle only when
  revealed, applying change marks at the original positions.
- For inline diffs use the pinned equal-line, fewer-than-ten-lines,
  no-deleted-newline and deletion-length tests. Render the deleted text as
  inline widgets and inserted text as marks, and label changed lines and
  their gutters. Omit the deleted body from their block widget and retain
  the merge controls there.
- Reuse shared decorations for normal chunks, gutter registration, and
  optional unchanged-line collapse. Keep block decorations state-driven so
  they are visible to the editor height model. Resolve syntax and slice
  deleted text when mounting or expanding a widget. Reuse unchanged widget
  descriptions on localized updates. Use the active language parser with
  host-supplied syntax class resolution because the shared Language package
  does not currently register highlighters as State extensions.

## Verification

The pinned repository contains diff and chunk fixtures. Its unified editor
has no separate upstream test file. Run source-derived State and rendering
contract cases with both native OCaml and Melange. Keep DOM event delivery,
layout, and CSS verification in the shared browser integration coverage.

[Pinned unified source](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/unified.ts)
