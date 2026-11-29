# Browser layers and custom selection

The reference is CodeMirror View 6.44.2 at
`139478818ccfd18b2625d3b6a7e5449087065225`, specifically `layer.ts`,
`draw-selection.ts`, and the layer and selection rules in `theme.ts`.

- A browser layer extension declares its placement, class and typed marker
  operations. The retained browser host mounts one element per active
  extension in the scroller, in the scroller's own document. Layer order
  follows resolved extension order within the above and below z-index bands.
  The elements are hidden from accessibility APIs and sit outside the
  editable content.
- The layer lifecycle follows EditorView updates, document-view rendering,
  state replacement and destruction. Each layer schedules a keyed marker
  measurement after mounting and after its update callback or a geometry
  change requests one. A rendered document update requests measurement by
  default. Marker measurement reads layout and writes reconcile existing DOM
  handles using the shared layer algorithm. Removing a layer calls its destroy
  callback, detaches its element, and makes pending requests inert.
- Layer coordinates are client pixels relative to the scroller's unscrolled
  layer origin. Inverse scaling converts them to CSS dimensions without
  changing the layer's origin. The browser uses its native coordinate hooks
  for caret edges and the shared UTF-16 view layout and bidi order for
  multi-rectangle selection backgrounds.
- On the retained browser host, the shared `Draw_selection.extension`
  enables a cursor layer above the content and a selection layer below it.
  Cursor blink duration and range-cursor policy follow the resolved options.
  Explicit selection transactions restart blinking. Focus controls cursor
  visibility; the selection background has focused and unfocused styles.
  The browser's native selection range stays synchronized for editing and
  accessibility. CSS hides its caret and, outside iOS, its selection fill.
  iOS keeps the native primary selection fill and may display custom handles.
- The View core exposes typed plugin and measurement lifecycle only. Browser
  layer handles, style writes, and browser classification stay in the Melange
  host. Native clients continue to use the existing shared selection geometry
  with their own drawing surface.
