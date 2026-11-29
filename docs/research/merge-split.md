# Side-by-side merge view

The reference is [`@codemirror/merge` 6.13.0](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/mergeview.ts),
including the [spacer algorithm](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/deco.ts)
at the same revision.

- Create two editable EditorViews with independent documents, selections and
  extensions. Store one ordered chunk list in the controller and in both
  editor states. Identify A and B independently of their display order.
- Validate each dispatch batch against the target's current state. Compose its
  changes and incrementally update chunks once against the other document.
  Append an effect-only transaction to the target's update and update the
  sibling with the same chunk list. Non-document transactions leave chunks
  untouched. Synchronously reentrant dispatch returns the EditorView busy
  error while a coordinated update is in progress.
- Reconfigure visual order, revert direction and renderer, highlight and gutter
  choices, collapsed ranges and the diff policy independently. Apply a
  changed diff policy on the next edit. Omitted options retain their values.
- Offer one revert control per chunk whose start is within both viewports,
  including endpoints. Position controls using A's line block. Retain custom
  content at a visible chunk index until it leaves or the controls are reset.
  Revert copies the source chunk's text using its configured line separator,
  adjusts the insertion and deletion at end-of-file, and dispatches to the
  destination with the `revert` user event.
- Compare measured line blocks across unchanged ranges, compensating for old
  spacers before each position and inserting new block spacers on the shorter
  side. Align inside long unchanged ranges when both viewport starts are
  inside them. Include the initial document-origin offset and reconcile the
  final content heights. Compare spacer positions and tolerate differences
  up to one pixel when deciding whether to dispatch.
- Use a typed host for view mounting, order, frame scheduling and cancellation,
  geometry and control transport. Coalesce requested frames, and remeasure
  after a viewport or height update when no frame is pending. An
  adjust-spacers transaction does not trigger another alignment by itself.
  Destroy both views and cancel pending merge work when the controller closes.
- Use existing chunk, unchanged folding and highlighting extensions. Keep
  native and Melange view logic shared, with detached views available for
  headless use. Native and Melange tests cover source-derived State and
  simulated-host paths. DOM placement, CSS and actual browser scrolling
  require the browser host.
