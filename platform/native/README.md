# Native host contract

This slice defines the host side of the editor boundary for the pinned
`@codemirror/view` 6.44.2 release (`139478818ccfd18b2625d3b6a7e5449087065225`).
The native library uses the shared lossless and immutable `Codemirror_unicode.Utf16.t`.
The adapter never converts a payload to Unicode scalars or UTF-8. All document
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
