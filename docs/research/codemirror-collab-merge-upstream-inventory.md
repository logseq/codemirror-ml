# CodeMirror 6 collaboration and merge upstream inventory

## Baseline and verification

| Package | Canonical source and exact revision | GitHub forwarding repository |
| --- | --- | --- |
| `@codemirror/collab` 6.1.1 | [Repository](https://code.haverbeke.berlin/codemirror/collab) · [`bf7e21fc94eca5fdea5212cadc8be725bd72d3df`](https://code.haverbeke.berlin/codemirror/collab/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df) | [`886bed4e1c1d77e77a12bfc3004bf4d08d96cc85`](https://github.com/codemirror/collab/commit/886bed4e1c1d77e77a12bfc3004bf4d08d96cc85) |
| `@codemirror/merge` 6.13.0 | [Repository](https://code.haverbeke.berlin/codemirror/merge) · [`d206cc871bf9f8bdaaa46e1030265da8bce468b5`](https://code.haverbeke.berlin/codemirror/merge/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5) | [`3bc269331394691dcce9784ba8c93b318d15535f`, 6.12.1](https://github.com/codemirror/merge/commit/3bc269331394691dcce9784ba8c93b318d15535f) |

Both canonical repositories and both forwarding repositories were cloned. The two collab checkouts have identical tracked source and tests. Both merge checkouts have identical tracked tests and different UI source. The canonical merge baseline includes collapsed-range invalidation, viewport alignment improvements, alignment with different document-top offsets, and truncation of large deleted hunks. [Merge changelog](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/CHANGELOG.md)

In each canonical checkout, `npm install --no-audit --no-fund` built the TypeScript distribution, and `npm test` passed on Node 24.21.0 and npm 10.8.3. Collab had 24 passing tests. Merge had 31. The resolved top-level packages were `@codemirror/state` 6.7.6 in both, `@codemirror/commands` 6.11.2 in collab, and `@codemirror/view` 6.44.2, `@codemirror/language` 6.13.1, `@lezer/highlight` 1.2.5 and `style-mod` 4.1.5 in merge. Both builds used `@codemirror/buildhelper` 1.0.2. The API inventory was checked against the generated declarations. Further observations are marked as source readings or Node probes. Browser layout and native rendering were outside this inventory's execution scope.

## Collaboration

### Public surface

| API or type | Contract |
| --- | --- |
| `Update` | `changes: ChangeSet`, `clientID: string`, optional readonly `effects: StateEffect[]`. A change set is still required for an effect-only update. |
| `collab(config?) → Extension` | Options are `startVersion` (0), `clientID` (generated), `sharedEffects: Transaction → readonly StateEffect[]` (empty). The name `CollabConfig` appears in declarations without a named export. |
| `receiveUpdates(state, updates) → Transaction` | Accepts the ordered suffix from the authority at the synced version. The result is an editor transaction based on the supplied state. |
| `sendableUpdates(state)` | Readonly queue of `Update & {origin: Transaction}`, in local creation order. The origin retains its original identity and coordinates through subsequent remapping. Reads do not mark entries sent or confirmed. |
| `rebaseUpdates(updates, over)` | Authority helper. Each `over` entry needs only `{changes: ChangeDesc, clientID: string}`. Returns the unacknowledged submitted updates mapped over the accepted suffix. |
| `getSyncedVersion(state) → number` | Authority log version consumed by this client. |
| `getClientID(state) → string` | Configured or generated ID. The facet returns an empty string outside collab. State-field-dependent APIs require collab to be installed. |

[Public API and implementation](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/src/collab.ts) · [Authority protocol example](https://codemirror.net/examples/collab/)

### Local bookkeeping, configuration and effects

- State contains the confirmed version and ordered unconfirmed queue. A local transaction with document changes or selected shared effects appends exactly one entry with the effective client ID and original transaction. Pure selection and annotation transactions append nothing unless the shared-effect callback returns an effect. The callback reads the transaction's start-state configuration. Only effects returned by that callback are shared. Arbitrary transaction annotations remain on the local origin unless the application transports their data explicitly.
- The extension creates its generated ID at construction using `floor(random() × 10^9).toString(36)`. Reusing the same extension object for a state reconfigure keeps the ID. Multiple extensions combine identical supplied settings and use the first generated ID when no explicit ID wins. Conflicting supplied settings use `combineConfig`'s error path. The synced version is initialized when the state field is created.
- An internal typed `collabReceive` annotation replaces the collab field when a receive transaction is applied. This path bypasses shared-effect collection. Local effects can be position-bearing or position-free. A type's mapper runs on each effect through the relevant `ChangeDesc`, can drop it by returning `undefined`, and preserves the relative order of survivors.
- For each received entry the confirmed version increments once, including local echoes and effect-only updates. An empty poll leaves the version and queue unchanged and returns a transaction with the internal receive annotation. A local-echo-only transaction similarly uses just the internal receive annotation in its spec. Any foreign-path entry gives a transaction with `Transaction.addToHistory=false`, `Transaction.remote=true` and `filter:false`, even if its `ChangeSet` is empty. These are the annotations explicitly emitted by collab. Core state may also supply standard annotations.
- Node probes verified that a local effect-only entry queues, its echo clears the queue without reapplying the effect or calling the collector, an empty poll keeps the version, and an effect-only foreign update carries the remote and history annotations. A remote insertion passes an installed change filter which rejects ordinary local changes.

[Collab state, configuration and transaction code](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/src/collab.ts#L26-L134) · [State effect and change types](https://codemirror.net/docs/ref/#state)

### Receive and authority rebase

In the following pseudocode, `map(x, over, before)` maps two changes sharing a starting document. With `before=true`, an insertion at the same position in `x` precedes one in `over`. The default is `false`. The diamond is `A.compose(B.map(A)) = B.compose(A.map(B, true))` on the resulting document.

| Step | Client `receiveUpdates` | Authority `rebaseUpdates` |
| --- | --- | --- |
| Scan | Walk the authority batch. Compare each received ID with the next pending local ID. A match consumes that queue entry. It maps the accumulated foreign changes over the queued original changes with `before=true` and maps accumulated received effects through the echoed entry's authority-side change set. The echo's own effects are skipped. A non-match maps accumulated effects through the received changes, appends the entry's effects in resulting coordinates and composes the received changes into the foreign accumulator. | Walk the accepted suffix. Compare its ID with the next submitted entry's ID. A match increments the skip count and maps the accumulated authority descriptor over the matching submitted changes with `before=true`. A non-match composes the accepted descriptor into the accumulator. |
| Drop | Remove the acknowledged queue prefix, including echoes interleaved with foreign updates. An incoming ID equal to the configured local ID enters the foreign path when there is no matching pending entry. | Drop the matched prefix from the submission. Deduplication is ordered and ID-based. It does not compare change equality, effects or request IDs. |
| Remap | For each remaining local update, compute `local.changes.map(foreign)`, then `foreign = foreign.map(local.changes, true)`. Map its effects over that newly mapped foreign set, keep the original transaction, and set the remapped entry's ID to the current configured ID. Compose the remapped local changes and map incoming effects through that composition before dispatch. | For each remaining submitted entry, map `local.changes.map(authority)`, then `authority = authority.mapDesc(local.changes, true)`. Map any supplied effects through the updated descriptor. The new record keeps `changes`, `effects` and `clientID`. |
| Finish | Dispatch the already mapped foreign changes and effects in local document coordinates. Client version includes all incoming entries, regardless of the net text difference. | With an empty input side the original updates array is returned. If only acknowledgements were encountered, return the original array or its sliced suffix without mapping. Preserve absent vs supplied effects semantically. |

Stable unique IDs, one totally ordered authority log, coherent document lengths, and a pending sequence in local creation order are protocol preconditions. The package supplies no transport, persistence, version negotiation, retry scheduling or general-purpose effect serializer. The authority helper expects the exact suffix accepted after the submitted base version. A Node probe put both peers at the same empty-document cursor and produced `BA` when authority accepted B before stale A. The effect position on A also mapped over B. Overlapping deletions, insertion inside deletion, resends and simultaneous edits are represented by the state change algebra. Undo and redo transform local history against foreign changes and send their own local changes through the same queue. There is no textual conflict-marker layer.

[Receive and authority rebase source](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/src/collab.ts#L78-L188) · [State OT contract](https://codemirror.net/docs/ref/#state.ChangeSet.map)

## Merge

### Public surface

| API or type | Contract |
| --- | --- |
| `Change(fromA, toA, fromB, toB)` | Immutable half-open coordinate tuple in the two input strings. Empty A denotes an insertion, empty B a deletion. Internal `offset` is omitted from the public declaration. |
| `DiffConfig` | Optional `scanLimit`, `timeout` in milliseconds, and `override(a, b) → readonly Change[]`. |
| `diff(a, b, config?)`, `presentableDiff(a, b, config?)` | Ordered string edit ranges. Presentation also applies word, line and short-gap cleanup. |
| `Chunk(changes, fromA, toA, fromB, toB, precise=true)` | Immutable line-oriented bounds, relative character change list, and precision flag. `endA`/`endB` are bounded end getters. Internal `offset` is omitted from the public declaration. |
| `Chunk.build(a, b, config?)` | Computes line chunks from two `Text` documents. |
| `Chunk.updateA(chunks, a, b, changes, config?)`, `Chunk.updateB(...)` | Recompute after a change on one side. Pass current `Text` for both sides and the edit descriptor from old to current on the edited side. |
| `MergeConfig` | `orientation: "a-b" or "b-a"`, `revertControls: "a-to-b" or "b-to-a"`, `renderRevertControl: () → HTMLElement`, `highlightChanges`, `gutter`, `collapseUnchanged: {margin?, minSize?}`, `diffConfig`. All optional. |
| `DirectMergeConfig` | `MergeConfig` plus required `a` and `b: EditorStateConfig` and optional `parent: Element or DocumentFragment`, `root: Document or ShadowRoot`. |
| `MergeView` | Constructor takes `DirectMergeConfig`. Public `a`, `b: EditorView`, `dom: HTMLElement`, `chunks: readonly Chunk[]`, `reconfigure(MergeConfig)`, and `destroy()`. The presentation order is independent of logical A/B identity. |
| `mergeViewSiblings(view)` | `{a, b}` in logical side order for a split editor, else `null`. |
| `getChunks(state)` | `{chunks, side: "a" or "b" or null}` or `null` without an initialized merge field. Empty chunks are a valid initialized result. Unified uses side B. |
| `goToNextChunk`, `goToPreviousChunk` | State commands with boolean dispatch result. |
| `unifiedMergeView(config)` | Editor extension. Config has required `original: Text or string`, optional `highlightChanges`, `gutter`, `syntaxHighlightDeletions`, `allowInlineDiffs`, `syntaxHighlightDeletionsMaxLength`, `deletedChunkMaxLines`, `mergeControls`, `diffConfig`, and `collapseUnchanged`. `UnifiedMergeConfig` has no named export. `mergeControls` takes a boolean or `(type: "accept" or "reject", action: MouseEvent → void) → HTMLElement`. |
| `acceptChunk(view, pos?)`, `rejectChunk(view, pos?)` | Unified commands that use explicit position or the main head, find the first chunk where `fromB ≤ pos ≤ endB`, and return whether a chunk was handled. |
| `getOriginalDoc(state)` | Returns the original unified `Text` state field. |
| `originalDocChangeEffect(state, changes)`, `updateOriginalDoc` | Constructs the typed effect `{doc: Text, changes: ChangeSet}` by applying the change set to the original. `updateOriginalDoc` is the exported effect type and can also be constructed directly. |
| `uncollapseUnchanged` | Position-bearing state effect for the start of a collapsed region, mapped through document changes with default `mapPos` association. |

[Package exports](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/index.ts) · [Public reference](https://codemirror.net/docs/ref/#merge)

### Raw diff and presentation

- Raw diff first resolves equality, strips common prefix and suffix, handles empty spans, containment of the shorter residual span in the longer via first substring match, and single-unit replacement. It next tries a sampled shared substring for a half-match split. The general search is two-frontier Myers with odd/even overlap tests and recursive bisection. Keep upstream's scan order and ties to reproduce exact hunk boundaries on repetitive text. A Myers-only implementation can reconstruct the target yet differ on the expected change tuples.
- Units are JS UTF-16 code units. Prefix, suffix, seed sampling and bisect have surrogate boundary handling. The published Unicode tests compare coordinates including emoji and skin tones. Presentation recognizes LF for line alignment and uses JS Unicode `Alphabetic` or `Number` for non-ASCII word characters when supported. The ASCII predicate counts letters and digits 1–9. It excludes `0` and `_`. Each directional word-boundary scan stops at neighboring changes and gives up after eight iterations if no boundary is found. Pin a Unicode data version or characterize differences across JS engines.
- Normalization joins touching changes when both sides meet, retrims matching prefix and suffix, and rotates plain insertions/deletions over matching neighbors, preferring the left move when both fit. It repeats until no range moves.
- Presentation leaves pure additions/deletions of length at most three alone in the word-alignment step. It may shift longer ones left/right if an adjacent fragment matches. Replacements and qualifying pure changes can expand to word boundaries. If word expansion does not apply, a pure addition/deletion can shift to a matching line boundary using a first then last LF test. Presentation finally absorbs unchanged gaps of fewer than three units when both sides meet the criterion. The output must reconstruct B when applied to A with content taken from B.
- The internal scan depth is `(scanLimit ?? 1e9) >> 1`. Direct diff and chunk calls have the raw default if no config is passed. Split and unified constructors use `{scanLimit: 500}` when no diff config object is supplied. Passing `{}` uses the raw default. Split reconfigure can replace the config for later edits without recomputing current chunks.
- Timeouts use an absolute deadline from `Date.now()` when the value is truthy. The Myers search tests the deadline on entry and every 64 depths, with a strict greater-than check. The early size check uses `minLen > scanLimit × 16`. The budget fallback is a recursive crude substring search which marks the run imprecise. Above `scanLimit × 64` the early path emits a whole-range replacement directly without setting that flag. A Node probe with configured limit 2, identical lengths 12 and 100, and all-different strings returned `precise=false` and `precise=true` respectively.
- Custom override bypasses built-in normalization and precision reset. The internal `diffIsPrecise` uses the previous module-level flag for an override. Raw `diff` returns the array supplied by the callback as-is. `presentableDiff` uses that same array as mutable scratch. A Node probe saw both the returned reference and its coordinates change in place under presentation. For a typed OCaml API, preserve observable range results, and make the precision and ownership policies explicit in the port spec.

[Diff implementation](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/diff.ts)

### Chunk construction and incremental recomputation

- Start and end are computed on both documents together. Round each start down to its line start, except when both inputs start exactly at the end of a non-final line, where both starts advance over LF. Preserve both end positions when they are both at line starts, otherwise round each up to one past its line's end. Clamp each raw `to` to at least its `from` and use side-relative offsets for member changes. An offset can be negative when a member contains a boundary newline. Split consecutive changes into separate chunks only if the next rounded start is greater than previous `to + 1` on both sides.
- An empty side has `from == to`. A final nonempty side can have `to == doc.length + 1`. Bounded `end = max(from, to - 1)` is used for valid document endpoints. Keep both endpoint forms, including zero-width insertions and deletions at EOF and adjacent trailing empty lines.
- For an edit, enumerate changed ranges across old and new documents. Expand each old range by 1000 code units in either direction, or start/end at document boundaries if the margin would cross them. Binary search the prior chunks for corresponding positions. Snap across both sides to a chunk's start/end when a boundary is inside it. Merge overlapping work ranges using the A coordinates and accumulate side-specific length deltas.
- Copy unaffected preceding chunks with accumulated side offsets. Diff corresponding slices for each expanded range, convert the changes back to chunks against the full new texts, and propagate that sub-diff's precision. Drop the old chunks touched on either side, with asymmetric boundary comparisons for copying and dropping. Preserve unaffected trailing chunks even at EOF. A zero-range edit returns the original chunk list. Unshifted copied chunks retain identity, and shifted copies share their original change array and precision.

[Chunk implementation](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/chunk.ts)

### Split view, navigation, and collapse

- The default orientation is A then B. Reordering the wrappers preserves logical sides, editor instances, documents, configurations and selections. The wrappers share a flex row around the optional center revert column. The outer container can be given a height to scroll; the inner editor wrappers clip overflow and the nested scrollers remain vertically visible. The two editor states each take their supplied doc, selection and extensions. Read-only behavior can be supplied through those extensions. The constructor optionally mounts the resulting outer host and forwards the supplied root to both editor views.
- Split dispatch composes all changes in an incoming batch against the first transaction's starting length. On any document-changing transaction, it updates only the edited side of the existing chunk model, applies the incoming batch and a chunk effect to the edited view, and sends the shared chunk array to the other view via a chunk-only effect. Selection and other no-document transactions update only their target. Both state fields hold the same current chunk array for rendering and navigation.
- Reconfiguration checks property presence. Supplying orientation can restore A then B. Revert controls are hidden by default, and supplying direction enables them. Omitting a key retains its current setting. Explicitly clearing the direction, renderer or collapse option updates the corresponding configuration. Gutter and character highlights default on and are independent. The collapse field is installed or reinitialized through its compartment. Changing only the diff config applies to later chunk computations. Destruction destroys both views, removes the host, and cancels any pending frame.
- In either view, normal chunk decoration visits chunks intersecting the viewport with `chunk.from < viewport.to && chunk.to > viewport.from`. Changes in document, viewport, chunk identity or merge facet cause recomputation. Nonempty sides receive changed line decoration, semantic `del` on A or `ins` on B, and optional side-colored gutter markers. Character ranges are clipped per line and skipped when `highlightChanges` is false. The theme handles light/dark colors, unobtrusive line backgrounds, underline-style spans, an inline deletion style, and translated control phrases.
- Split revert controls are materialized only when the corresponding chunk starts are both inside their respective viewports, with inclusive edge checks. They follow the A line block's measured top and are keyed by chunk index. The default button has translated title and aria label `Revert this chunk` and an arrow pointing to the physical destination. A custom renderer returns the element and upstream supplies position, data index and delegated mousedown handling, including clicks on descendants.
- Split revert is a directional copy from one side to the other, using source text from `srcFrom` through `max(srcFrom, srcTo - 1)`. Append the source editor's line break only when the source side is nonempty and `destTo ≤ dest.length`. Target the interval from `destFrom` through `min(dest.length, destTo)`. Dispatch one `"revert"` user event and prevent the handled mouse default. This handles pure additions/deletions and unterminated final lines.
- Align the start of unchanged regions using measured line-block tops and block spacers on the shorter side. Use a top spacer when document tops differ by more than 0.5 px. For an unchanged region longer than 1000 code units with both viewport starts strictly inside it, add a second alignment point at the later relative viewport start. Remove prior spacer contributions from the measurements as positions advance, and equalize content height with a bottom spacer. The source compares internal offsets with epsilon 0.01 and skips spacer updates when positions match and height differences stay within one pixel. The bottom A branch uses `docDiff < epsilon` literally. The frame scheduler coalesces work, checks changes in both scrolling elements' `offsetTop`, and remeasures on height/viewport changes while suppressing its own spacer-update loop.
- Navigation inspects the main selection head. It searches chunk intervals by raw `from`/`to` with inclusive comparisons. From inside a chunk it selects the adjacent one in the requested direction. From a gap it selects the first chunk in that direction. It wraps around, returning false when there is no merge configuration, no chunk, or the cursor is in the only chunk. On success set one selection at the chosen start, emit `"select.byChunk"`, and emit a scroll effect for the range from raw `to` back to `from`. Hit testing here uses raw `to`; unified accept/reject use bounded `endB`.
- Collapse is opt-in, with a default three-line margin around changed chunks and a four-hidden-line minimum. The leading gap has no margin at document start, and the trailing gap has none at EOF. In completely unchanged documents the full line range may collapse. Each range is a block replacement with a translated `"$ unchanged lines"` control and estimated height 27. The click dispatches the expansion effect at the collapsed range start. In split view the widget click also maps the position across the previous corresponding chunk ends and dispatches to the sibling. A programmatically dispatched effect removes that exact start on its target side. After an edit, fold decorations map through the changes, and folds that touch a newly changed chunk are removed. Ordinary edits do not rebuild the whole set of folds.

[Split layout and actions](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/mergeview.ts) · [Shared chunk state and navigation](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/merge.ts) · [Decoration, spacing and fold behavior](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/deco.ts) · [Theme](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/theme.ts)

### Unified view and conflict resolution

- A string original is split on CRLF or LF and stored as `Text` in original state A. A supplied `Text` is used directly. The editable view is B. Initial chunks compare both. On a single transaction changing both docs, apply `Chunk.updateA` using the new original and the transaction's *old* editor document, then `Chunk.updateB` using the new original and new editor document. A headless Node probe changed both sides to the same new text in one transaction and ended with zero chunks.
- `updateOriginalDoc` takes both the resulting original and the change set from the prior original. Per source, chunk computation takes the first matching effect, while the original field loops over all matching effects and retains the last resulting document. The well-defined common path has one original-change effect per transaction. Specify the repeated-effect behavior in a differential fixture before adopting stronger constraints in a typed adapter.
- One block widget anchored before the B chunk start displays removed text above new text. The widget and its built DOM are cached using the change-array identity. It renders controls before checking for content and keeps them for pure insertion and inline layouts. Controls default on. The default translated buttons are Accept and Reject, run on mousedown, prevent default, and resolve the current editor position from the DOM. The custom factory is called with each of the two action kinds and its event handler.
- Deleted blocks use line elements and semantic `del` with clipped character decorations, a placeholder break for blank lines, and optional parser/highlighter for the active language. Syntax highlighting is enabled by default and parses the deleted fragment in isolation for qualifying spans. Deleted block widgets carry a separate gutter marker. A large deleted range displays visible head/tail lines and a clickable `"$ more lines"` placeholder. This is independent of unchanged-region folding.
- The 6.13.0 constructor hardcodes 3000 and 2000 in its effective config. Thus the declared `syntaxHighlightDeletionsMaxLength` and `deletedChunkMaxLines` values are ignored at this revision despite the changelog's stated intention. The truncation check uses the difference between ending and starting line numbers, so a difference of 2000 is still fully rendered. In the truncation branch, source uses full-document `gapStart`/`gapEnd` with a renderer indexing a chunk-local string and shares the highlighting iterator across head, tail and expansion. These are source-level observations. Characterize blocks starting after position zero and repeated expansion before deciding bug-for-bug behavior.
- Inline presentation is opt-in. It requires equal A/B line counts below 10, rejects deletion spans containing LF, and requires total deleted units strictly below `endA - fromA - 2 × lineCount`. It places deleted text immediately before B content as an inline widget, plus changed text marks, an inline-changed line class and an optional inline-specific gutter. The block's original text is hidden, while its controls remain. The override path emits its changed text marks independently of the global `highlightChanges` switch.
- `acceptChunk` copies the B hunk into A. It reads B through `endB`, appends the editor's line break only if B is nonempty and A's raw end is within A, and caps the replaced A interval at A's length. It sends an `updateOriginalDoc` effect and `"accept"` user event. `rejectChunk` instead copies the original through `endA` into B, appending the editor's line break only if A is nonempty and B's raw end is within B. It caps the replaced B interval and sends an editor change with `"revert"`. An unmatched position returns false without dispatch. Zero-width B accepts a hit at the hunk's exact point. A headless Node probe verified no dispatch on a gap and that both actions clear a single changed EOF line by modifying their respective sides.
- Split and unified merge implement two-document comparisons and directional chunk application. There is no third base, conflict marker parser, automatic three-way resolution, or remote-authority protocol in this package.

[Unified extension, actions, and widgets](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/src/unified.ts)

## Test inventory and port mapping

The 55 rows below correspond one-to-one to tests executed at the pinned commits. Preserve each fixture's transaction/event order and assertions. The right column records the assertion target or fixture output for the shared OCaml suite. The source links point to the full fixtures and intermediate expectations.

### Client collaboration, 14 tests

| Upstream title | Port assertion target |
| --- | --- |
| converges for simple changes | Two feedback-connected peers agree on `...hiok!`. |
| converges for multiple local changes | Delayed A with two local edits receives intervening B edits and reaches `hiXYAB`. |
| converges with three peers | Three clients reach `XYUVAB`. |
| converges with three peers with multiple steps | One delayed client in the three-client case yields the same `XYUVAB`. |
| supports undo | B undo leaves `AB`, then subsequent peers reach `bABC`. |
| supports redo | Undo then redo plus new edits reaches `abABC`. |
| supports deep undo | Full history isolation and delayed remote insertions. Check every undo/redo checkpoint through final `hello! bye`. |
| support undo with clashing events | Overlapping delete and local inserts yield `DoBC!A`, then `o!A`; head is 3. |
| handles conflicting steps | Overlapping deletions and insertion followed by two local undos converge to `ace`. |
| can undo simultaneous typing | Check `A12 Bxy`, `A Bxy`, and `A B` with grouped local undo per client. |
| allows you to set the initial version | Query configured version 20. |
| client ids survive reconfiguration | Compare client ID before and after reconfiguring with the same extension instance. |
| associates transaction info with local changes | Sendable entry retains exact originating transaction identity. |
| supports shared effects | Effect-only marks and delayed inserts. Check local marks `1-3=a`, `4-6=b`, final document `BhellAo`, and marks `2-4=a,4-7=b` on both sides. |

[Client fixtures](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/test/test-collab.ts)

### Authority rebasing, 10 tests

The authority test harness rebases stale sends over the accepted suffix, applies each surviving update to server text, and flushes sends and receives at the end. Preserve the convergence assertions across server and peers as well as explicit expected text.

| Upstream title | Port assertion target |
| --- | --- |
| works for simple cases | `abcde` after one stale send. |
| works for multiple rebased changes | `0abcde` after rebasing two local changes. |
| works for multiple peer changes | `01abcde` when accepted and proposed batches both have several changes. |
| works with local unconfirmed changes | `0xyz` with one residual local change after the acknowledged entry. |
| works with multiple local unconfirmed changes | `!x01yz` with two pending changes. |
| works with local changes sandwiched between peer changes | Interleaved own echoes and newer foreign changes yield `UVW-XY!Z`. |
| works when multiple sets of local changes are in-flight | Repeated submit and overlapping suffix reads yield `AB1XY2Z.3?`. |
| can handle two changesets from the same client on top of each other | Successive local edits inside a replacement yield `ay?yyxde`. |
| properly undoes rebased changes | Undo one's rebased replacement after a foreign replacement, leaving `? two`. |
| works for random input | 100 schedules of increasing length, three peers, three candidate changes per editing event, send/receive events, final flush and convergence. Use replayable seeds and serialize failures. |

[Authority fixtures](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/test/test-rebasing-collab.ts)

### Chunk computation, 12 tests

| Upstream title | Port assertion target |
| --- | --- |
| enumerates changed chunks | Two chunks in 1,000 lines, exact extents around lines 500 and 700 on A/B and sub-change offsets. |
| handles changes at end of document | Trailing empty-line addition yields A `[4,4]` and B `[4,5]`. |
| can update chunks for changes | A-side prefix and B-side middle/EOF updates grow chunk count to 3 and 5, with exact line/chunk bounds including `length + 1`. |
| can handle deleting updates | A removes first 100 units. Chunk starts A `[0,4283,6083]`, B `[0,4383,6181]`. |
| clears chunks when a is set to equal b | Inserting B into empty A produces no hunks. |
| drops old chunks when a doc is cleared | One deletion-side range after clearing A. B's raw end is `B.length + 1`. |
| works for changes inside changed code | Insert in an existing A-only chunk and assert `2-7/2-2`. |
| handles changes that overlap with the start of chunks | Include a 1,100-unit line spanning margin and assert remaining `1109-1113/1109-1109`. |
| tracks chunk precision | Both initial hunks precise. Editing the second with scan limit 100 preserves first precision and marks second imprecise. |
| properly copies over unaffected insertion/deletion chunks at end of doc | Early edit keeps both hunks, including unaffected EOF insertion/deletion chunk. |
| correctly handles changes to empty doc | Clearing B to match initially empty A removes the old invalid chunk. |
| properly drops ranges at the start of the document | Insertion to leading newline region retains exactly one hunk. |

[Chunk fixtures](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/test/test-chunk.ts)

### Raw diff, 5 tests

| Upstream title | Port assertion target |
| --- | --- |
| produces close to minimal diffs | 1,000 generated mutation cases, reconstruct B, compare preserved and inserted lengths to a 10% margin. |
| doesn't cut in the middle of surrogate pairs | Seven exact shapes for emoji substitution, skin tone, and insertion/deletion with prefix/suffix context. Compare UTF-16 coordinates and reconstructed text. |
| handles random input | 1,001 pairs of 100-unit strings over the fixture's `AAACGTT` alphabet, reconstruct B. |
| can limit scan depth | 10,000 disjoint units per side, scan limit 500, upstream runtime below 100 ms. Supplement with deterministic limit/precision test. |
| can time out diffs | Same disjoint inputs, timeout 50 ms, upstream runtime below 100 ms. Use an injected clock for deterministic cutoff semantics along with a real-runtime check. |

[Raw diff fixtures](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/test/test-diff.ts)

### Presentable diff, 14 tests

Assert exact serialized diff shapes as well as reconstruction of B. Here `[a/b]` depicts an edit with the corresponding A and B slices.

| Upstream title | Expected serialization |
| --- | --- |
| grows changes to word start | `one [two/twi] three` |
| grows changes to word end | `one [iwo/two] three` |
| grows changes from both sides | `[drop/drip]` |
| doesn't grow short insertions | `blo[/o]p` |
| doesn't grow short deletions | `blo[o/]p` |
| does grow long insertions | `[oaks/oaktrees]` |
| does grow long deletions | `[oaktrees/oaks]` |
| covers words that contain other changes | `[Threepwood/three]` |
| aligns to the end of words | `fromA[/ + offA]` |
| aligns to the start of words | `[offA + /]fromA` |
| removes small unchanged ranges | `[one->two/a->b]` |
| moves indentation after a change | `x\n[   foo/]\n   bar\n   baz` |
| aligns insertions to line boundaries | ` x,\n[/ y,]\n z,\n` |
| aligns deletions to line boundaries | ` x,\n[ y,/]\n z,\n` |

[Presentation fixtures](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/test/test-diff.ts)

## OCaml implementation and verification plan

### Shared computation and typed API

1. Define and test CodeMirror-compatible `Text`, `ChangeDesc`, `ChangeSet`, `EditorSelection`, transaction and effect machinery before porting either package. A shared text coordinate must be UTF-16 code units even if a native host stores UTF-8 or uses byte or grapheme indices. Use an abstract code-unit position type and conversions at host edges. Preserve LF normalization and distinguish a valid document endpoint from a raw chunk boundary. If arbitrary JavaScript strings are in scope, explicitly model unpaired surrogate units and test them across both builds.
2. Give update IDs and versions distinct types and use immutable records. Make the wire update, pending local update with original transaction, and authority suffix entry distinct types. Use abstract typed effect and annotation keys with existential packaging for mixed lists and typed mapping that returns an option. Keep the protocol queue ordered. Use effect codecs only at the application transport boundary. Share version, prune/remap and same-position OT semantics through one portable collab core.
3. Build the portable merge computation as raw diff, presentation cleanup and incremental chunk modules. Use one ordered change representation with distinct absolute and chunk-relative ranges, and an explicit raw versus bounded chunk end. Use variants for `A | B`, orientation, copy direction and accept/reject. Model partial reconfiguration with explicit retain/set/clear semantics where a setting can be removed. Keep reusable diff workspaces isolated per computation or context, avoid a shared native mutable frontier, and inject a clock for deterministic budget tests. Document the chosen override precision and ownership contract using pinned characterization fixtures. If public parity requires prior-call precision, model that state explicitly in the compatibility layer.
4. Use shared pure planners for chunk navigation, whole-line chunk copy/reject, unified original-state changes, fold ranges, semantic decorations, inline eligibility, truncated-deletion segments, and spacer placement over measured geometry. Keep source content, logical sides, actions, state effects and accessibility labels in the shared model. Keep both views' chunk snapshots coherent under a batch. Key preserved chunks and widgets so unaffected inputs do not churn.
5. Put mount/root handling, widget factories, actual event routing, viewport and line-block measurement, scheduling, style realization and syntax-highlight integration in UI adapters. The Melange adapter can use DOM nodes, browser animation frames, editor view extensions and CSS. A native adapter needs equivalent editor surface capabilities, a layout/measurement interface, native theme tokens and input routing; it should run the same policy against native measurements. Validate aligned rows and shared scrolling under both adapters. Core tests alone cover computation and transactions; both adapter suites are required for behavioral parity.

### Additional parity coverage

The pinned merge tests exercise diff and chunk computation. The tracked collab suites exercise state, peers, history, and marks. The following coverage is needed to close API and UI gaps beyond the 55 ports.

| Area | Additional verification |
| --- | --- |
| Collab configuration and annotations | Default ID shape and no-extension query, reusable and combined extensions, start version and conflicting configuration, local selection/annotation-only, effect-only local and remote, empty receive, own-only and mixed batch, remote annotations and filter bypass, and immutable origin through rebase. |
| Authority and effects | Same-position tie ordering, delete/delete and delete/insert overlap, queue prefix deduplication with accepted foreign entries before/between echoes, repeated sends, same ID without a pending match, empty arrays and empty change sets, absent/empty effects, and dropped or reordered-by-mapping positions. Check version, server text, pending output and effect payloads after each event. |
| Raw diff correctness | Exact JS differential fixtures for ambiguous matches, non-ASCII alphabetic and numeric classes, `0`, underscores, word-scan limits, UTF-16 scalar boundaries, lone surrogates if supported, override reuse/return shape, and budget cutoff around both early size thresholds. Test deterministic deadline and characterize fallback speed independently. |
| Chunk incremental edges | Zero changes, edits at both margins, many disjoint work windows and overlaps, preserved offsets and precision, LF/trailing empty line, sentinel and zero-width sides. Compare exact incremental output to the pinned incremental oracle. On generated inputs assert ordered ranges and reconstruction; a from-scratch computation may choose a different valid presentation alignment. |
| State commands | `getChunks` without merge and with empty hunks, logical sides, sibling or null, navigation wrap, raw-end hit, single hunk no-op, correct selection and scroll effect, and transaction event names. Unified original replacement with simultaneous B edit and repeated original effects. |
| Shared copy/revert | Insertion, deletion, replacement, first line, zero-width chunk, EOF with/without final LF and configured CRLF. Check target-side text, source preservation, exact dispatch type and no dispatch outside hit bounds. Exercise both split directions and both unified actions. |
| Split adapter | Logical identity despite orientation reversal, original selections/extensions, custom renderer and descendant click, root/mount, per-side scroll/viewport measurement, default and custom gutters, reconfiguration including diff-only, stable viewport controls, multiple transactions per edit batch, and destroy between scheduling and measurement. Use measured geometry for wrap, asymmetric fonts/panels, collapsed sections, a viewport inside a large unchanged span, top/bottom padding, and repeated-measure convergence. |
| Collapse and unified widgets | Fold minimum/margin and both document edges, mapped uncollapse effect, sibling click/position mapping, fold invalidation on touching edits, inline thresholds and no-inline multiline deletion, pure insertion controls, localized button names, custom controls, changed/gutter styles, syntax highlighting threshold, large deleted hunk truncation/expansion with nonzero start, empty deleted lines, and both documented limit settings. |

Run the same 55 mapped cases and portable property/differential cases on native and Melange. Store the pinned JavaScript fixture inputs and expected outputs with the shared tests, plus a seed and failing schedule for generated traces. Run state and commands with a headless editor adapter where possible. Reserve measured rendering, event delivery, custom widgets and UI lifecycle cases for real browser and native hosts.

### Compatibility decisions to record before implementation

- Use the canonical commits above as the behavioral baseline. Keep the tracked JS dependencies and their resolved versions with the oracle so change mapping, transaction filtering and view behavior remain reproducible. Keep upstream MIT licensing and attribution with the ported source.
- Establish explicit parity decisions for override array mutation and retained precision, the direct whole-range precision shortcut, ignored deletion limit settings, absolute offsets in large deletion widgets, repeated original-update effects and the asymmetric bottom spacer comparison. The first two were verified in Node. The other cases are source observations and need targeted oracle fixtures, especially for UI behavior. Changing a pinned quirk should be a named compatibility decision backed by a test.
- Record layout parity in behavioral terms for the native adapter. DOM classes, root types and browser event objects belong to the Melange host surface. Line mapping, pane alignment, navigation, viewport filtering, control semantics and lifecycle should be comparable in both.
