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

## Style module mounting

The style sink follows [style-mod 4.1.5](https://code.haverbeke.berlin/marijn/style-mod/src/commit/016e312a96913014ac794434ab777cbd2c5c0344/src/style-mod.js).
Each root retains its first sink. A document with a head uses a dedicated
`<style>` at the head's first child. A root without a head uses a constructed
sheet when it exposes adopted sheets and its owning window provides
`CSSStyleSheet`. Constructed sheets are shared across eligible roots of the
same document. The fallback attaches a dedicated style tag directly to its
root. A later mount reattaches a removed or moved sink and retains the
position of a sink that is already attached.

Style tags update their text only when module order changes and apply only
nonempty nonce values. A supplied nonce is compared with the live
attribute, including after an external change. Constructed sheets apply
the upstream indexed `insertRule` sequence, including retained older CSSOM
rules after conflicting mount order. Attachments prepend the shared sheet
only when absent and preserve the other adopted sheets. Browser exceptions
retain upstream partial application. A root that exposes adopted sheets but
lacks an owning window throws when testing the constructor, as upstream does.

The host consumes compiled `Style_mod.t` values and makes one conversion
from portable UTF-8 to JavaScript strings per changed style tag or appended
CSSOM rule. Mounting generated themes or highlights and matching their
selector scopes are responsibilities of the editor integration.
