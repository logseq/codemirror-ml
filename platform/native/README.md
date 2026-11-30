# Native host contract

This slice defines the host side of the editor boundary for the pinned
`@codemirror/view` 6.44.2 release (`139478818ccfd18b2625d3b6a7e5449087065225`).
The native library uses the shared lossless and immutable `Codemirror_unicode.Utf16.t`.
The core host contract transports lossless UTF-16 payloads. All document
positions and lengths are UTF-16 code units, including offsets within a
surrogate pair. Directed selection and caret association cross the boundary.

## Host operations

| Native module | Upstream operation | Responsibilities |
| --- | --- | --- |
| `Geometry` | `editorview.ts`, `cursor.ts`, `viewstate.ts`, `dom.ts` | Supply physical client-space geometry, exact or estimated hits, affinity-sensitive caret rectangles, grapheme rectangles, font metrics, shaped runs, and observable clipping and scroll targets. |
| `Clock` | `requestAnimationFrame`, `setTimeout`, `Date.now` in `editorview.ts`, `domobserver.ts`, `input.ts`, and `tooltip.ts` | Defer cancellable frames and timers using one monotonic millisecond clock. A frame snapshots pending callbacks. The view owns measure coalescing, all-read-before-write ordering, and the bounded viewport stabilization loop. |
| `Input` | `input.ts`, `domobserver.ts`, and `dom.ts` | Carry keyboard, pointer, focus, selection, native text proposals, marked-text lifecycle, clipboard, and drag/drop facts. Apply default prevention and propagation stopping independently. |
| `Surface` | `docview.ts`, `tile.ts`, `panel.ts`, `tooltip.ts`, `gutter.ts`, `layer.ts`, `decoration.ts` | Provide ordered, retained, measurable nodes for editor content and extension surfaces. Moving or updating an existing node preserves its identity. Layout-sensitive native widgets can contribute their measured rectangles and receive routed events. |
| `Host`, `Fake_host` | Free functions and host API calls made by the View package | Assemble a view-scoped capability record. Provide a reference host with controlled clock, geometry, scrolling, event delivery, clipboard, text input and retained surfaces, all executable without JavaScript. |

## Lifecycle and coordinates

- Run a host and its callbacks on one UI domain. The host can be detached.
  Geometry may be unavailable, including for content outside the rendered
  range. An imprecise query may produce an estimate where a precise one fails.
  Geometry reads observe the latest layout sample.
- Distances are floating-point logical pixels. Client rectangles include
  surface transforms and clipping is reported in client space. Scroll offsets
  are in each target's unscaled local space. Increasing an offset moves the
  content toward the left or top. The toolkit normalizes axis conventions and
  reports actual, possibly clamped movement so the view can visit outer
  ancestors with corrected geometry.
- A retained node has one owner, at most one parent, and an ordered sibling
  position. Inserting an attached node moves it. Detaching it preserves its
  handle for reuse. Release nodes after detaching them and removing their
  children. Editor geometry and tracking use the same node handles as input
  targets. Surface roots stay alive for the lifetime of the host.
- Native IME sends proposals against the revision of the surrounding text it
  last received. Edits carry an old document range and optional post-edit
  directed selection. Each toolkit maps its local indices into document
  units. The shared input layer accepts, rejects or maps proposals and
  publishes updated surrounding text and its marked range. A commit that
  changes the text sends a proposal before the marked-text lifecycle event.
- Clipboard operations keep missing formats distinct from present empty
  payloads. System clipboard replacement is atomic. Event-scoped transfers
  support synchronous reads and writes and cancellable asynchronous file
  reads. Clipboard and drop filters and ordering policy belong to the shared
  input layer.
- Subscribe once for the life of a view and cancel the subscription on
  teardown. Cancel outstanding callbacks and file reads and release surfaces
  during teardown. Events are synchronous and may be produced by the toolkit
  as a consequence of a host command. The view owns observation, precedence,
  capture and widget filtering policy.

## Reference verification

Reference tests in `test/native/host_contract.ml` exercise these prerequisites
for replay of the pinned View suite.

| Host contract test | Pinned upstream behavior it supports |
| --- | --- |
| Frame snapshot and timer order | `webtest-draw.ts:68` lazy redraw and `editorview.ts` measure scheduling |
| Measured and estimated position geometry | `webtest-coords.ts` caret sides and wrapped or bidirectional hit testing |
| Scroll targets and clamped deltas | `webtest-draw.ts:120` range scrolling and the ancestor loop in `dom.ts` |
| Focus, key, selection and IME delivery | `webtest-motion.ts:33,56` selection read/write, `webtest-events.ts` event delivery, and `webtest-composition.ts:377` composition updates |
| Clipboard and asynchronous file transfers | The paste format fallback and drop file callbacks in `input.ts` |
| Retained surfaces and pointer capture | `webtest-draw.ts:347` node reuse, the widget update cases in `webtest-draw-decoration.ts`, and the mount and pointer operations used by panels, gutters, layers and `webtest-hover.ts` |

The fake reads layout and shaping samples supplied by the test. This allows
out-of-view, transformed, wrapped and bidirectional fixtures without a font or
window server. Repositioning an existing sibling uses constant-time linked
edits. Cross-parent moves walk only the destination ancestry to guard against
cycles. Timer scheduling and cancellation use an indexed heap with storage
proportional to pending timers. No fake operation copies a document or keeps
an event history.

Complete upstream test replay requires the shared View, input and layout code
to drive this boundary. Toolkit-specific validation belongs in a real host
suite for focus, system clipboard, trusted pointer and keyboard events,
hardware IME, accessibility, font shaping and scroll geometry.

## Retained reference layout

`Retained_host.create` mounts the production `Editor_view` over
`Editor_host.bind_retained`. The host measures the actual retained tile
tree, including block wrappers, widgets, and virtual gaps. The editor owns the
content root. Embedders mount and position their own nodes in the panel,
gutter, layer, and tooltip slots. Panel and gutter insets reserve space in the
scrollport. Auxiliaries are positioned relative to their slot or parent. The
scene can be sampled in client pixels, with explicit clipping and back-to-front
paint order.

| Native module | Corresponding View responsibilities |
| --- | --- |
| `Editor_render.Mounted`, `Editor_host` | Retained document reconciliation and host measurement handoff in `docview.ts`, `tile.ts`, and `editorview.ts` |
| `Retained_layout`, `Layout_shaper` | Host text measurement, wrapping, position lookup, visual rows, and caret edge queries consumed by `viewstate.ts`, `docview.ts`, and `cursor.ts` |
| `Retained_host` | Scrollport, pixel-addressable glyph cells, and surfaces for `draw-selection.ts`, `panel.ts`, `gutter.ts`, `layer.ts`, and `tooltip.ts` |
| `Fake_host`, `Input` | Deterministic clock, synchronous native event transport, injectable clipboard, and revision-tagged input payloads analogous to host interactions in `input.ts` and `domobserver.ts` |
| `Editor_text_input` | Bounded surrounding text and transaction-backed native selection and IME proposals after extension handlers |

The reference `Layout_shaper.monospace` uses fixed cells and explicit tab
stops with shared grapheme and bidi logic. Glyph cells serve as deterministic
paint commands. The reference layout treats inline widgets as boundaries
between shaped text runs. Directional styles on marks, rich line breaking,
font fallback, real glyph rasterization, and decoration styling require a
toolkit renderer. The shared View owns editor transactions, virtual viewport
policy, decoration and widget lifecycle, and scrolling strategies. The
reference backend supplies one scrollport and reports its actual scaled
geometry and clamped movement. Its paint scene is independent of GUI display
scale, OS theme, and wall time.

The retained host publishes at most 4096 UTF-16 code units of surrounding
text. A native proposal must carry the current document revision. Clipboard
storage and transfer events are provided through `Input`. Copy, cut, and
paste commands are supplied by extensions or the host application.

The native tests drive the actual editor lifecycle through frames, document
updates, scrolling and teardown. They cover scaled wrapping and affinity,
graphemes containing astral and unpaired UTF-16 units, retained identities,
virtual gaps and scroll anchors, surface clipping and paint order, partial
height measurements, and stale IME and selection proposals.

### LUI integration boundary

`Textarea_host` mounts a real `Editor_view` behind a toolkit text leaf. With
the experimental LUI native host, register that leaf through
`Lui_window.Ui.register_textarea`. The bridge projects the editor's document and
main selection onto the textarea and turns edits and selection proposals into
revisioned UTF-16 input. CodeMirror transaction filters, history extensions and
keymaps operate on the real view. Typing offers the edit to CodeMirror
`beforeinput` and input handlers. Paste uses the CodeMirror paste history
annotation.

```ocaml
module Textarea = Codemirror_ml_native.Textarea_host
module Ui = Lui_window.Ui

let register ui store ~node editor ~window_focused ~keyboard =
  let revision = ref None in
  Ui.register_textarea ui store ~node
    { snapshot = (fun () ->
        let { Textarea.text; anchor; head; revision = current } = Textarea.snapshot editor in
        revision := Some current;
        { Ui.text; selection = { anchor; head } });
      propose = (fun { Ui.previous_text; edit; selection = { anchor; head }; source } ->
        let edit = Option.map
          (fun { Lui_event_payloads.from_; to_; insert } ->
            { Textarea.from = from_; to_; insert }) edit in
        Option.iter (fun revision ->
          ignore (Textarea.propose editor ~revision ~previous_text ?edit ~source ~anchor ~head ()))
          !revision);
      focus_changed = (fun content_focused ->
        Textarea.set_focus editor ~content_focused
          ~window_focused:(window_focused ()));
      key_down = (fun key mods ~repeat ->
        match keyboard key mods ~repeat with
        | None -> false
        | Some key -> (Textarea.key_down editor key).prevent_default) }
```

- Create one bridge per mounted textarea. Supply a cancellable UI clock in
  monotonic milliseconds, the platform keymap setting and a focus callback that
  focuses the native leaf. Register after the leaf is present in the native
  store. On OS window focus changes, report the actual node and window focus
  via `Textarea_host.set_focus`.
- Convert only the key-down facts the driver knows. Use `Input.Named` for
  named keys such as `Enter` and `Input.Character` for translated character
  keys. LUI handles committed text and clipboard. Space has an explicit
  handled-key path in LUI. Other physical keys and translated text commits
  arrive independently, so handle printable insertions in the typing hooks.
- Publish external updates with `Ui.sync_textarea` before repaint. To reflect
  model changes back into the application, observe CodeMirror transactions.
  The textarea's ordinary input and selection callbacks are replaced while
  registered.
- Let LUI lay out, paint and hit-test the textarea. Use a content-height
  textarea inside a LUI scroll container for multiline documents. Supply
  positive logical viewport bounds to `Textarea_host.resize` after layout.
  Call `Ui.reveal_textarea_caret` after layout when an input or transaction
  needs the native caret revealed in its nearest scroll container.
  A driver can forward actual scroll deltas to `Textarea_host.scroll_by` for
  the reference viewport. On unmount, cancel the LUI registration and destroy
  the editor.
- Set the textarea's ordinary label and accessibility identifier. The native
  tree exposes one text control with the projected text.

The textarea path paints plain text and one selection. Multiple selections,
syntax styling, folds, decorations, rulers and extension surfaces such as
gutters, panels and tooltips need a custom LUI renderer. Reference view
geometry is approximate and separate from the toolkit's shaped coordinates.
The driver schedules ancestor scrolling and caret reveal. Fixed-height internal
textarea scrolling and CodeMirror scroll effects targeting the actual LUI
viewport are outside this adapter. LUI owns marked text and OS candidate
positioning and forwards committed replacements. CodeMirror composition-phase
events, clipboard transfer handlers, platform text ranges for additional
selections or extensions, and CodeMirror-specific accessibility actions still
require a fuller binding. Windows UI Automation value edits currently follow
the ordinary textarea event path.
