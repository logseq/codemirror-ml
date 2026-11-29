# Melange DOM host boundary

The host follows [CodeMirror view 6.44.2](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225).
The Dune library `codemirror-ml.melange` supplies browser capabilities to the
future editor view. It can be imported in Node before any DOM exists.

## Host contracts

| Module | Upstream responsibility | Contract |
| --- | --- | --- |
| `Utf16` | JavaScript strings used throughout `view/src` | Document text and event text stay in native JavaScript strings. Bulk construction and reading use code units, including unpaired surrogates. |
| `Dom` | `dom.ts`, `docview.ts`, `tile.ts` | Construct nodes in an explicit document; mutate individual nodes and attributes in place. Resolve document or shadow roots through slots and parents. Expose native identity and DOM point offsets. |
| `Selection` | `dom.ts`, `docview.ts`, `domobserver.ts` | Read root-scoped selection where supported, with the owner document as fallback. Preserve anchor and focus direction and clip reported offsets to the respective node's size. |
| `Geometry` | `dom.ts`, `tile.ts`, `cursor.ts` | Forward browser-coordinate measurements for element and text ranges; allow the caller to reuse a scratch range for one document. |
| `Input` | `input.ts`, `domobserver.ts` | Expose typed browser event subscriptions, synchronous default prevention, keyboard/pointer/composition/input payloads, and clipboard and drag data. Listener removal retains the registration's capture mode and is idempotent. |
| `Dom_observer` | `domobserver.ts` | Observe the edit subtree using upstream mutation flags. Expose each delivery, pending records, disconnect and restart in native order. |
| `Edit_context` | `editcontext.d.ts`, `domobserver.ts` | Detect the constructor in the target element's window and expose text, selection, bounds, and composition at the browser boundary. |

Document positions remain in the shared view and state packages. For DOM
points the offset counts UTF-16 code units on text nodes and child nodes on
element nodes. Geometry uses CSS pixels and preserves native rectangle order.
Mutations and events are read lazily where the browser already offers indexed
collections. Local DOM edits preserve node identity. The host performs no
unconditional full-document iteration, string transcoding, or layout read
during a write.

## Integration

The measured/view, tile, decoration, clipboard policy and input state machines
are separate integration slices. They will own scheduling, DOM-to-document
mapping, composition and browser workarounds, transaction production, and
restoring selection after updates. They can hold this library's abstract
handles and convert text to and from the shared UTF-16 representation through
code units. The scaffold does not expose that representation yet. Native
hosts use separate adapters and can continue to compile with no DOM runtime.

## Verification scope

The local contracts cover lossless text, document/shadow roots, selection
direction and clipping, incremental mutation delivery and lifecycle, native
geometry, and event/clipboard/IME transport. They isolate the host from
layout and state policy. Run the Node suite with `dune build @melange-tests`
and the Chromium suite with `dune build @melange-browser-tests`. The latter
uses a temporary browser profile and accepts `CHROME_BIN` for an installed
Chromium, Google Chrome, or Chrome for Testing headless shell. EditContext
assertions run when that browser exposes the constructor.

The local tests exercise the boundary used by upstream `webtest-coords.ts`,
`webtest-draw.ts`, `webtest-draw-decoration.ts`, `webtest-events.ts`,
`webtest-domchange.ts`, and `webtest-composition.ts`. The release ledger's
369 `view` browser cases still require the integrated editor. This slice
does not register any of them as ported.

The contract tests use browser layout and mutation delivery. Clipboard,
drag, keyboard, and IME events are dispatched synthetically. Trusted OS
input, Safari shadow-selection recovery, legacy clipboard and focus
workarounds, and Firefox/Android/iOS behavior remain to be validated with
the editor integration.
