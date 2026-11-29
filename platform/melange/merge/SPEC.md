# Melange merge mounting

The browser adapter targets [CodeMirror Merge 6.13.0](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5).
The portable Merge package owns chunk updates, editor transactions, collapse
and alignment policies, and the view decorations. The browser adapter realizes
those policies through the retained editor host.

## Mounts and ownership

- The split mount returns the shared Merge view and its outer
  `.cm-mergeView` DOM element. It mounts two retained editors in the initial
  orientation, with the optional revert column between them. Reconfiguration
  moves the existing editor nodes. A caller can style the outer element to
  enable shared vertical scrolling. The editor scrollers retain independent
  horizontal scrolling.
- The single-editor mount returns the ordinary EditorView and its DOM element.
  It accepts a configured EditorState or an initial document, selection and
  extensions. Install `Unified.unified_merge_view` to use the unified
  presentation and commands.
- Both mounts accept a typed parent and explicit document or shadow root.
  Infer the root from the parent when possible and use the global document
  otherwise. Construct detached DOM with the chosen root's owner document.
  Support a stylesheet nonce through the existing Style Mod adapter. The
  mount owns the elements and event subscriptions it creates.

## Render and input

- Render each portable merge widget description into typed DOM elements or
  UTF-16 text nodes. The widget provider can build during initial view creation.
  Event actions resolve the widget root against the current retained document
  at event time. Reveal replaces its own placeholder and requests measurement.
  Remove subscriptions when the retained widget is destroyed. Keep input
  isolation within interactive widgets, preserving ordinary editor events.
- Derive changed-line and deletion-widget gutter rows from the shared viewport
  layout and marker ranges. Keep gutter DOM outside contenteditable. Apply
  geometry in editor CSS pixels and rerender after viewport changes and
  measurement.
- Realize the pinned merge styles with Style Mod. Split control nodes retain
  identity at stable chunk indexes and refresh after orientation or control
  renderer changes. Route delegated mouse-down through the current control
  action. Actions on custom nodes receive the current chunk position in A and
  can cancel the default revert. Set the translated accessible label and title
  on default controls.

## Measurement

- Read document origin from the retained host and measured positions in client
  coordinates. Report scroller offset relative to the split editor row so
  scrolling the shared container does not masquerade as a layout change.
  Convert to local CSS pixels when assigning control, spacer and gutter styles.
- Clip the retained editor viewport to the shared split scroll container.
  Shared container scroll and resize invalidate each editor's measurement.
  Alignment requests use the root document's animation frame scheduler and
  are cancellable. Keep work bounded by the layout's rendered windows and the
  shared merge package's chunk/control updates.

## Verification

The pinned merge archive ships `test-diff.ts` and `test-chunk.ts`. These
are covered by the repository's existing portable upstream suites. Browser
fixtures exercise the adapter-specific DOM contract with headless Chrome
through `dune build @test/upstream/merge/browser/melange-browser-tests`.
They require Chrome or Chromium on the machine, with `CHROME_BIN` available
for an explicit executable path.

The mount uses the current retained editor input and selection host. Browser
mutation-to-State editing, IME, and generic editor panel rendering depend on
that host. The merge adapter's input actions and measurements can be verified
with dispatched EditorView transactions and DOM events.
