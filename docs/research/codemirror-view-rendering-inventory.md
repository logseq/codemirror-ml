# CodeMirror 6 view rendering and document layout

## Upstream baseline

| Checkout | Commit | Role |
| --- | --- | --- |
| [Canonical view repository](https://code.haverbeke.berlin/codemirror/view) | [`8a90c7f7cd110aab365568221c37a3faa12794b8`](https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8) | Primary source and tests. Main, dated 2026-11-28. Its manifest reports 6.44.2. |
| [Canonical view 6.44.2 tag](https://code.haverbeke.berlin/codemirror/view/src/tag/6.44.2) | [`139478818ccfd18b2625d3b6a7e5449087065225`](https://code.haverbeke.berlin/codemirror/view/commit/139478818ccfd18b2625d3b6a7e5449087065225) | Released tag target resolved with Git. Use an explicit SHA to distinguish release and main. |
| [GitHub view mirror](https://github.com/codemirror/view) | [`fbff59ba004d80d8c914f64c42586387b08706ac`](https://github.com/codemirror/view/commit/fbff59ba004d80d8c914f64c42586387b08706ac) | Forwarding checkout, dated 2026-04-15. Its manifest reports 6.41.0. |
| [Canonical state repository](https://code.haverbeke.berlin/codemirror/state) | [`651084c8a322b3a19b2bb3e00eee7d4a61d641af`](https://code.haverbeke.berlin/codemirror/state/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af) | State contracts and dependency source, version 6.7.6. |
| [Canonical dev repository](https://code.haverbeke.berlin/codemirror/dev) | [`fcab058c5b4713a6d3965278589d8ec9960bca70`](https://code.haverbeke.berlin/codemirror/dev/commit/fcab058c5b4713a6d3965278589d8ec9960bca70) | Workspace and test discovery reference. |

This inventory uses local clones of the canonical repositories. The scope is the editor view and its rendering, layout, and public integration seams. It includes a source map for input and UI extensions where they affect rendering. The target `logseq/codemirror-ml` is untouched.

## Public API inventory

| API | Surface relevant to the port |
| --- | --- |
| `EditorView`, `EditorViewConfig` | Construct from state or state configuration with optional parent, root, initial scroll effect and dispatch override. The view exposes state, viewport, visible ranges, visibility, composition state, DOM surfaces and root. It supports transaction dispatch/update, state replacement, focus, tab focus mode, root migration, teardown, plugin lookup, and measurement scheduling. |
| `EditorView` geometry and motion | `documentTop`, `documentPadding`, `scaleX/Y`, `contentHeight`, `elementAtHeight`, `lineBlockAtHeight`, `viewportLineBlocks`, `lineBlockAt`, `domAtPos`, `posAtDOM`, `posAtCoords`, `posAndSideAtCoords`, `coordsAtPos`, `coordsForChar`, `defaultCharacterWidth`, `defaultLineHeight`, `lineWrapping`, `textDirection`, `textDirectionAt`, `bidiSpans`, `moveByChar`, `moveByGroup`, `moveVertically`, `moveToLineBoundary`, and deprecated `visualLineSide`. |
| `EditorView` extension points | `decorations`, `outerDecorations`, `blockWrappers`, `atomicRanges`, `bidiIsolatedRanges`, `perLineTextDirection`, `lineWrapping`, `styleModule`, `theme`, `baseTheme`, `themeClasses` (instance), `darkTheme`, `cspNonce`, `editorAttributes`, `contentAttributes`, `editable`, `announce`, `updateListener`, `exceptionSink`, `focusChangeEffect`, `scrollIntoView`, `scrollSnapshot` (instance), `cursorScrollMargin`, `coveredMargins`, deprecated `scrollMargins`, `scrollHandler`, `domEventHandlers`, `domEventObservers`, `inputHandler`, clipboard input/output filters, mouse selection style and drag/click policies, `findFromDOM`. |
| Plugin and input types | `Command`, `ViewPlugin`, `PluginValue`, `PluginSpec`, `ViewUpdate`, `logException`, `DOMEventMap`, `DOMEventHandlers`, `MouseSelectionStyle`, `KeyBinding`, `keymap`, `runScopeHandlers`, `rectangularSelection`, `crosshairCursor`. |
| Rendering types | `Decoration`, `DecorationSet`, `WidgetType`, `BlockType`, `BlockWrapper`, `BlockInfo`, `Direction`, `BidiSpan`, `Rect`, `layer`, `LayerMarker`, `RectangleMarker`. |
| Built-in rendering extensions | `drawSelection`, `getDrawSelectionConfig`, `dropCursor`, `scrollPastEnd`, `placeholder`, `highlightActiveLine`, `highlightSpecialChars`, `highlightWhitespace`, `highlightTrailingWhitespace`, `MatchDecorator`. |
| Adjacent UI exports | `showTooltip`, `Tooltip`, `TooltipView`, `tooltips`, `getTooltip`, `hoverTooltip`, `HoverTooltipSource`, `hasHoverTooltips`, `closeHoverTooltips`, `closeHoverTooltip`, `activateHover`, `repositionTooltips`, `showPanel`, `PanelConstructor`, `Panel`, `getPanel`, `panels`, `showDialog`, `getDialog`, `lineNumbers`, `highlightActiveLineGutter`, `gutter`, `gutters`, `GutterMarker`, `gutterLineClass`, `gutterWidgetClass`, `lineNumberMarkers`, `lineNumberWidgetMarker`. |

`src/index.ts` marks `__test` internal. The height-map and bidi tests use it to reach `HeightMap`, `HeightOracle`, `MeasuredHeights`, `QueryType`, `ChangedRange`, `computeOrder`, `moveVisually` and the height-change flag. Some public method signatures refer to types documented in their defining module without exporting those names from the barrel. Keep behavioral compatibility and the public export map as separate checklists. [Export barrel](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/index.ts)

## Editor lifecycle and update ordering

1. The view creates a content element, scroller, outer wrapper and live region. It resolves the document or shadow root, constructs `ViewState`, clips a configured scroll target, initializes plugins and observation/input handlers, creates `DocView`, mounts styles, applies attributes and requests a measure. Font readiness can trigger a fresh measurement. An initially detached editor is supported.
2. `dispatch` is bound to the view. It accepts one transaction, an ordered transaction array, or multiple specs merged into one transaction. `update` checks every transaction's starting state against the preceding state by identity. Update and state replacement reject reentrancy. A direct update on a destroyed view still advances its stored state without drawing, an implementation behavior alongside the public teardown contract.
3. For a regular transaction, update viewport and height state from document changes and static decorations, map scroll intent and bidi cache, update plugins and input state, render the document, mount changed styles, apply attributes/announcements and sync selection. Plugins can write before document rendering. On redraw `docViewUpdate` runs after document changes. Update listeners see the completed update. A change to the phrases facet takes the full `setState` path.
4. `setState` replaces view state, resets plugins and tile tree, clears the bidi cache, reapplies styles/attributes and restores focus if previously held. Plugin instances are otherwise reused by registered identity on reconfiguration. A failing create/update deactivates the plugin and reports the exception. A failed update attempts teardown. The plugin lookup is optional even if registered.
5. `requestMeasure` schedules one animation frame and deduplicates request identity. For a non-null key, a new request replaces the previous request with the same key. Reads precede writes and callbacks wait while the viewport changes. A failed read skips its write. A measurement iteration can produce a transaction-free `ViewUpdate`, redraw and measure again. The convergence guard reports repeated restarts. Layout queries guarded by `readMeasured` can synchronously settle a pending measure while idle and reject layout reads while updating. `viewportChanged` and `viewportMoved` differ when a range shift can be explained by the change mapping.
6. Moving an existing DOM view between roots retargets observation and remounts styles. Destroy blurs focused content, destroys plugins, inputs, tiles and observer, removes the outer node and cancels its timer and scheduled measure.

[Constructor and updates](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L180-L416) · [Measurement and attributes](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L418-L606) · [ViewUpdate and plugins](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/extension.ts)

## Height map and viewport

- **Height oracle.** The balanced tree aggregates document length and height with explicit line breaks. It contains compressed runs of estimated lines, concrete text blocks, widget blocks and branches. The oracle starts with default text metrics and estimates wrap height using average character width and estimated line length. Measurements materialize relevant parts of sparse gaps. A change expands to affected old line/block boundaries, then rebuilds only corresponding spans from the new document, working from last change to first. Replacement ranges and significant inline widgets influence height. Mark-only changes are ignored by height decoration comparison.
- **Block queries.** `elementAtHeight` returns the actual constituent block under a document-relative height. `lineBlockAtHeight`, `lineBlockAt` and `viewportLineBlocks` can return a joined logical line whose constituents include text and widgets. `BlockInfo` provides `from`, `length`, `top`, `height`, derived `to` and `bottom`, optional widget, and widget-generated line breaks on text. Wrapper padding or borders can appear as zero-length, measured widget-range blocks. Nested wrapper measurements accumulate spacing.
- **Clipping and overscan.** Browser geometry produces a content-local pixel viewport intersected against relevant ancestors and the window. Height queries snap the chosen document viewport to block boundaries. The total overscan margin is 1,000 px, biased in the direction of scroll. Retention tests prevent constant redraw while an existing viewport provides enough coverage. `inView` uses positive visible width and height. The view handles hide/show, resize, print, and detached-to-attached transitions.
- **Selection and visibility.** Main selection anchor and head can add small separately drawn block viewports outside the main viewport. The exposed `viewport` remains the main range and `visibleRanges` comes from scanning the main viewport's significant replacements and long-line gaps with a size threshold of 20 document units. DOM can exist outside `viewport` for a selection endpoint, and DOM for a non-visible position may correspond to a placeholder. A programmatic scroll target outside the viewport first relocates viewport coverage around its head.
- **Two kinds of virtualization.** Offscreen blocks are represented by inclusive block-gap replacements with estimated or measured heights. Long text blocks can also contain horizontal or vertical line gaps. Wrapped gaps can snap to visual-line starts and preserve estimated hidden extent when measuring the rendered line. The planner avoids main selection endpoints and reuses near-identical gaps. Horizontal gap planning is disabled for a non-wrapping RTL editor. The browser strategy constrains rendered horizontal gap size to 2,000,000 px and compresses off-viewport height above a 7,000,000 px document-height threshold while keeping drawn windows at unit slope. Forward and inverse height conversion must agree.
- **Invalidation.** Font and computed wrapping style, scale, padding, editor/content width or height, observed size/mutations, viewport motion, or explicit `requestMeasure` can invalidate measurements. `DocView` retains a measured content minimum width associated with a document range and resets it when that range changes or metrics refresh.

[ViewState](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/viewstate.ts) · [HeightMap](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/heightmap.ts) · [DocView measurements](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L396-L524)

## Decorations, widgets, and the document tree

| Mechanism | Behavior to preserve |
| --- | --- |
| Range-set substrate | Mapped and ordered `RangeSet` values, endpoint association, deletion tracking, set precedence, span enumeration, and point ranges drive output and invalidation. The source index of a decoration matters while sweeping spans. Source order and mark identity both matter even if tag and attributes compare equal. |
| Marks | Nonempty, noninclusive by default, with per-end inclusivity taking precedence. Default tag is `span`. Class and attrs combine. Higher-precedence marks are inner. Line breaks close marks, and partially overlapping outer/lower-precedence marks can split the inner mark. Equal adjacent ranges may remain physically separate when they represent distinct ranges. `outerDecorations` join at the bottom of the precedence stack. |
| Lines | Zero-length decoration points attach attributes at the line start. They track the position before edits using `TrackBefore`. Line join/split can change which line gets attrs. Attribute merging appends classes and style text while ordinary attributes follow priority order. |
| Point widgets | Zero-length, with side clamped to -10,000…10,000. Sides order peers and determine affinity. Default block ordering places nonpositive block widgets before all inline widgets and positive ones after them. `inlineOrder` mixes block and inline positions. Inline point decoration mapping tracks deletion. The block map mode tracks before or after according to the sign of its start side. |
| Replacements | Consume document length while displaying an optional widget or hidden placeholder. Inline defaults are noninclusive, block defaults inclusive. Wrongly oriented or disallowed empty ranges raise errors. Overlapping points can shadow lower-precedence points. Replacing a line break can join text into one rendered line. Selection endpoints may remain in replaced text. `atomicRanges` is a separate movement/deletion policy and permits direct programmatic selection inside. |
| Direct and functional sources | Direct decoration sets feed the height map. Functional sources get the view after viewport calculation. Rendering rejects block widgets and replacements covering a line break from functional sources. Joined outer decorations carry a dynamic flag when any outer source is functional. The exact placement and timing of validation matters for parity. |
| Block wrappers | Wrap line and block-widget starts in the wrapper range. The public comment excludes the end. The pinned builder includes starts exactly at either endpoint, and the test with `"a\nb\nc"` and wrapper range `0..2` requires both first and second lines to be wrapped. An empty range at a block start can also wrap that block. Later source indices are outer in the pinned precedence test. Within one source, higher rank is outer, with rank defaulting to 50 and clamped to 0–100. Independent wrappers can produce separate nodes even if their descriptors are equal. |
| Widget protocol | Construct lazily, compare only widgets of the same type (physical identity or `eq`), offer `updateDOM` for a different same-type instance, and destroy the widget when its rendered handle is dropped. Reused DOM survives both equal and successfully updated instance changes. A rejected update causes fresh construction and disposal of the old handle. Preserve event filtering (default ignore), optional custom coords, editable status internal to the renderer, estimated height (`-1` unknown), and line breaks for inline widget layout. Block widgets require explicit remeasurement when height changes unless an observed change already schedules it. |

The current implementation builds a retained tile tree. `DocTile` contains `LineTile`, block `WidgetTile` and nested `BlockWrapperTile` children. A line contains `TextTile`, `MarkTile`, widgets and zero-length browser widget buffers. Newline accounting is an explicit one-unit break after a tile. Covered positions count toward document length even if hidden. A `TilePointer` walks old segments by logical offset. `TileUpdate` preserves unchanged ranges, rebuilds changed spans, merges or reopens marks, maintains wrapper/range identities and uses a bounded cache to reuse whole tiles or only their rendered handles. It never reuses one handle twice in a pass. The DOM renderer syncs expected order and attributes, updates back-pointers, and destroys dropped tiles. Text runs are chunked at 512 code units upstream. Empty lines and terminal uneditable content can use a trailing `br` to support browser caret placement. Zero-width-image widget buffers also support caret placement and selection around noneditable elements.

Rendering remains incremental without an active composition. Text or decoration changes, block-wrapper changes, viewport gaps, and dirty host nodes can each invalidate rendering independently. Unchanged line/mark/widget nodes may survive a redraw. Edits through a hidden range preserve its original document text when the browser DOM is read back. All of these contracts can be exercised using ordinary transactions and offscreen/onscreen transitions. During browser IME composition, the focused text node and ancestors have additional continuity constraints. `DocView` and `TileUpdate` isolate that case, including disabling reuse across the composition range. Keep the ordinary rendering model independently testable.

[Decoration and widgets](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/decoration.ts) · [Tile building](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/buildtile.ts) · [Tile tree](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/tile.ts) · [DocView reconciliation and virtual gaps](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts)

## Coordinates, text direction and selection

| Query or subsystem | Behavioral contract |
| --- | --- |
| Geometry spaces | Public hit tests and caret/character rectangles use client coordinates, like `getBoundingClientRect`. `documentTop` is the client Y of the first line, with top padding already added. Block tops are relative to that origin. Layer rectangles are relative to the scroller's document origin and use an inverse transform on scaled hosts. Distinguish layout-unit and client-space values. Upstream supports translation and scaling; rotations and other transforms are outside the geometry contract. |
| `posAtCoords` and `posAndSideAtCoords` | Y chooses a measured or estimated block. Above/below the document clamp to start/end. For an unrendered block inside the document, precise queries can return null and imprecise queries return a position estimate. Hit testing inside a measured block widget chooses its start or end based on vertical midpoint. Text scanning uses client rectangles, bidi, and line/inline widget geometry. Association identifies the adjacent side, including wrap and bidi ambiguities. |
| `coordsAtPos` | Side chooses before/after with fallback to an available tile and a bidi-aware flattened caret edge. A block gap returns null. When the requested side points outside a logical line and its edge is a non-dominant span, use the outward visual edge. Widget callbacks can supply custom rectangles. Inline widgets, replacements and marked widgets each affect boundary selection. Separate the public before/after API from the special internal strong-side requests used by selection geometry. |
| `coordsForChar` | Measures the grapheme cluster beginning at the requested text offset. Can return null for replaced text, line breaks and unrendered content. For wrap spaces it uses the position before the wrap. It skips widget geometry and respects RTL rectangles. |
| `domAtPos`, `posAtDOM` | DOM-native queries distinguish a text code-unit offset from an element child index. A position in a gap may map near a placeholder. A foreign DOM node is an error. Multiple node/offset pairs can be equivalent caret locations, especially at mark and text boundaries. |
| Direction and motion | Default direction comes from content style. Per-line direction is opt-in and reads drawn line style. `bidiSpans` considers direction and isolates, caches over mapped unaffected lines, and uses trivial order above 4,096 UTF-16 units. Visual character movement follows cluster boundaries and can cross line breaks. Vertical motion preserves a goal column and uses geometry or estimates. Atomic ranges affect motion independently from decoration presence. |
| Host selection | State can hold multiple ranges, while the DOM has one main selection. Convert via tile mapping and avoid spurious writes to equivalent locations. Retain reverse selection orientation, anchor/head affinity, behavior in noneditable content and wrap association where the native cursor is shown. Isolate browser-specific selection timing, temporary readback suppression, and widget-boundary fixes inside the DOM adapter. |

[Public geometry and motion](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L616-L864) · [Cursor and coordinate scanning](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/cursor.ts) · [Tile mapping and selection synchronization](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L161-L398) · [Bidi](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/bidi.ts)

## Scrolling

- `scrollIntoView` is a mappable state effect accepting a position or a selection range. Each axis supports `nearest`, `start`, `end` and `center`, with `nearest` and 5 px margins as defaults. Transaction selection scrolling targets the main range's head, preserving affinity. A subsequent explicit effect can override the pending target. Full-range scrolling uses the union of available endpoint rects and the range orientation to choose an edge when everything cannot fit. Scroll handlers run in facet order and can claim the target.
- Scrolling runs once the measurement loop has usable geometry and stable viewport coverage. The DOM adapter iterates scrollable ancestor axes, handles CSS scaling and actual clamped scroll deltas, and uses RTL-aware horizontal start/end alignment. It accounts for windows, shadow hosts and slotted nodes, stops at fixed/sticky boundaries, and adjusts remaining ancestors using the rect after scrolling. The visual viewport has an extra mobile fallback.
- `coveredMargins` supplies absolute client-coordinate occlusion edges tied to a covering element. Apply occlusion while visiting the relevant scroll ancestry. The old `scrollMargins` uses distances and is translated into covered edges. Gutters and panels supply occlusion information. `cursorScrollMargin` controls the requested distance from edges independently.
- `scrollSnapshot` stores a line reference, relative vertical offset from that line, and current horizontal scroll. Its effect restores the editor scroller only and can be mapped through changes.
- Passive scroll stabilization uses a measured reference block or bottom alignment. The old anchor position maps through edits. Once remeasured, adjust by the change in anchor height, ignoring subpixel-scale changes and suppressing corrections in selected iOS momentum/ancestor-scroll cases. A user scroll between update and measurement invalidates a stale anchor. Upstream covers variable-height content entering the viewport and both middle and end stability. `scrollPastEnd` contributes bottom padding based on scroller height, line height and existing top padding.

[Scroll effects and margins](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/extension.ts) · [Scroll reconciliation](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L418-L518) · [Ancestor scroll algorithm](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/dom.ts#L103-L262) · [Target resolution](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L526-L569)

## Layers, themes and surrounding UI

- **Layers.** `layer` installs a plugin and ordering facet. A layer lives inside the scroller above or below text, is aria-hidden, and runs mount/destroy hooks. Its update can schedule marker recomputation, with document-redraw refresh enabled by default. Markers measure in the read phase and write from resolved geometry. Same-length same-type/equal marker arrays skip rerendering. Other updates attempt positional `update` or create a node, then remove leftover nodes. `RectangleMarker` stores document-relative left/top/height and optional width. For a cursor it emits one rectangle or none. Selection rectangles split by wrap and bidi boundaries, can span across full intervening rows, and account for block widgets, layout clipping, and padding.
- **Selection overlays.** `drawSelection` uses a cursor overlay and a background underlay. Defaults are a 1,200 ms cursor blink, range cursor drawing enabled, and iOS selection handles enabled. Secondary ranges are drawn explicitly. The main native selection highlight remains on iOS, where it cannot reliably be hidden. The DOM backend also handles browser-specific caret/selection styling and blinking animation resets.
- **Theming.** The DOM adapter needs root-scoped StyleModule mounting, generated theme classes and CSS names, base and dark/light classes, explicit wrapper selectors through `&`, and `&dark`/`&light` substitutions in base themes. A CSP nonce is passed when mounting. Theme, content classes and attributes affect actual geometry, including wrap, font metrics, padding and width. Base CSS defines stacking, flex sizing, default preformatted text and wrap behavior, widget buffers, selections, gutters, tooltips and panels. `class` and `style` combine across facets and single-valued attrs use precedence. Preserve DOM class/tag/attribute contracts where extensions or downstream styles observe them.
- **Adjacent extensions.** Gutters consume visible line/widget blocks and render line numbers, range markers, classes and widget markers. Panels have top/bottom placement, mounting, updates and destruction. Tooltips combine anchor measurement and container positioning with hover state, asynchronous sources, and active/close effects. Dialogs render via panels and manage focus/result handling. Treat these modules as public parity workstreams sharing the same geometry and extension seams. The built-in active-line, placeholder, whitespace and special-character extensions exercise the mark/line/widget extension model. `MatchDecorator` scans viewport-oriented spans and incrementally remaps decorations when possible.

[Layer API and renderer](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/layer.ts) · [Selection drawing](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/draw-selection.ts) · [Base theme](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/theme.ts) · [Gutters](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/gutter.ts) · [Panels](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/panel.ts) · [Tooltips](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/tooltip.ts)

## Recommended OCaml architecture

| Component | Responsibilities and boundaries |
| --- | --- |
| `State` | Persistent text, line lookup, UTF-16 offset/index conversion, transactions, changes, facets/effects, selections and indexed range sets. One line break is one logical position even when serialization uses CRLF or another separator. Keep offsets abstract and provide indexed UTF-16/UTF-8 mappings at the platform boundary. Cursor movement consumes clusters, while state exposes code-unit positions. Preserve state identity for transaction-chain validation. |
| `Decoration`, `Document_tree` | Use variants for mark, line attrs, point widget, replacements, wrapper and visible/virtual fragments. Use ordered range cursors for the span sweep. Expose safe constructors that encode zero-length and positive-length rules. Give each retained object a stable handle identity and carry its document extent and boundary affinity. Model consumed length and line breaks explicitly. Produce a patch with preserve, update, adopt and dispose operations. |
| `Height_map`, `Viewport` | Height estimates and measured-block updates, position/height indexing, selection-end windows, block and long-line gaps, scroll anchor mapping. Model measurement samples as records such as `{block; height; space_before}` instead of overloading negative numbers. Place the upstream browser height cap and line-gap size limit in a backend policy consumed by the planner. Make measurement invalidation and height-change tracking per view. |
| `View` | One shared transaction and plugin orchestration implementation. Abstract transaction batches, update flags, layout generations and mounted/destroyed state. Give public callbacks typed view capabilities. Use separate read/write operations for measurement and keyed requests. The geometry snapshot returned by read includes visible rect, font/content metrics, block rects, transforms and occlusion. Keep expensive details lazy. Associate read results with a document/viewport generation to protect native async layout, with a synchronous adapter path that preserves browser query behavior. |
| `Geometry` and `Scroll` | Separate document offset, layout/content pixel and client pixel types. Put measured/estimated distinctions, nullability and affinity into return types. Share scroll intent, viewport selection, anchoring, grouping and selection-marker policy. The backend supplies host clipping/scroll ancestry plus a local hit-test interface with visual rows, cluster spans and widget boxes. Do not derive measured hit tests from average character width. |
| `Melange_dom` | Realize tiles as editable DOM nodes. Maintain node/offset mapping, MutationObserver/diff and DOM readback, browser selection writes, native event propagation, browser platform policies, contenteditable and EditContext integration. Host fonts, CSS, DOM rect queries, scrolling and shadow root migration here. Keep user-provided `HTMLElement` widget/layer/tooltip elements and unrestricted style modules in this adapter's API. |
| `Native_view` | Render retained fragments with toolkit-specific text shaping, fonts, wrap rules, bidi visual placements, accessibility, clipboard, input events, native IME and scrolling. Support equivalent semantic lexically styled roles and layout outcomes, measured in the native coordinate system. Use native widget handles and customizable rectangle or layer builders. A DOM-specific callback has no native interpretation unless its author provides a native implementation. |

For widgets, use a typed widget-family descriptor with an existential value and a family equality witness. Within a family, `eq` compares payloads and `update` receives both old and new payloads plus a backend handle. A functor can provide platform-specialized widget and event signatures while sharing lifecycle and ordering. For measurements, store an existential `read : read_context -> 'a` paired with its own `write : write_context -> 'a -> unit`. OCaml abstract types, finite variants and witnessed equality let clients express valid decoration and geometry operations without unsafe casts. Keep the public Melange DOM escape hatches so users can install custom editors and widgets with the same powers as upstream.

### Port sequencing and interface dependencies

1. Freeze the upstream SHA and specify state/selection offsets, range ordering, mapping, and the public API. Implement shared fixtures that can be read by both the TypeScript oracle and the OCaml test suites. Record DOM-specific and native-equivalent assertions per case.
2. Implement sparse height map, ordinary decoration sweep, virtual viewport and retained render plan against a deterministic fake renderer and measure backend. Share stable fixture IDs and source links across workstreams. Test incremental reconciliation against a full rebuild for equivalent output and track handle identity independently.
3. Integrate state/update scheduling and both renderer backends in parallel once the operations, coordinate spaces and widget protocol are frozen. Implement DOM readback, DOM composition continuity, and native host input using their own pipelines. Upstream browser state lives in `input.ts`, `domobserver.ts`, `domchange.ts`, `domreader.ts` and the selection part of `docview.ts`. Native IME needs platform position/range/formatting conversions for the same document behavior.
4. Add geometry, scrolling, overlays, themes and surrounding UI extension parity. Test with matched font, direction, wrapping, viewport and scale. For native comparisons use logical fragments, document ranges, association, scrolling and normalized bounds. For Melange compare actual DOM shape and handle reuse, client geometry and observer behavior using the upstream browser fixture assumptions.

[State text coordinate model](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/README.md) · [DOM observation and EditContext](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts) · [DOM text readback](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domreader.ts) · [DOM change conversion](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domchange.ts)

## Upstream tests and coverage

The pinned checkout registers 393 cases across 12 suites. The 24 Node cases passed locally using the original height-map test source bundled with the pinned view and state source via esbuild and run with Mocha. The 369 browser cases were enumerated by registering the original test suites with inert test callbacks. Browser assertions were not executed. The pinned workspace runner discovers Node and browser tests and defaults to Chrome for browser tests. The browser helper mounts a real view into `#workspace`, destroys the previous fixture, and requires real page focus for selected cases.

| Suite | Cases | Main assertions and port target |
| --- | ---: | --- |
| HeightMap | 24 | Sparse gaps, materialization, heights, balance, incremental edits and lookup boundaries. Shared deterministic tests. |
| Bidi | 136 | 40 visual-order checks against the browser, 80 forward/backward motion cases, 4 directional registrations of cluster/non-joiner cases, 12 isolate regressions. Shared corpus plus real browser oracle. |
| Composition | 30 | IME text at line edges and in marks/widgets, cancellation on overlap, DOM wrapper mutations, line changes and multicursor behavior. Browser adapter and native intent equivalents. |
| Coordinates | 31 | Text, wrap, decorations, bidi, widget sides and mixed heights, null outside rendering, and outward edges of non-dominant spans. Browser geometry and native matched fixture parity. |
| Direction | 2 | Default and per-line CSS directions. Adapter integration. |
| DOM change | 27 | Input diff, line joins, CRLF/custom separators, hidden ranges, DOM-node reuse, readonly and attribute repair. Browser adapter with shared edit/diff fixtures where relevant. |
| Draw decorations | 97 | Render order, overlap, endpoints, widget reuse/destroy, replacement selection, block geometry and wrappers. Shared rendering model plus DOM identity and native lifecycle assertions. |
| Draw | 27 | Edit rendering, empty lines, lazy rendering, virtual gaps, scroll targets and stabilization, root styles, attrs, size observation and chunking. Shared and host-specific cases. |
| Events | 7 | Built-in/custom order, short-circuit, observers and plugin binding. Shared ordering plus Melange event integration. |
| Extension | 6 | Viewport updates, plugin notifications and arguments, attribute effects and phrase resets. Shared lifecycle plus host attrs. |
| Hover | 4 | Tooltip membership, movement and closure. Renderer geometry and elapsed-time integration. |
| Motion | 2 | Read/write equivalent DOM selection positions. Melange selection adapter. |

[Pinned workspace runner](https://code.haverbeke.berlin/codemirror/dev/src/commit/fcab058c5b4713a6d3965278589d8ec9960bca70/bin/cm.js#L352-L364) · [Browser fixture](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/tempview.ts)

## Parity risks and regression priorities

- **Offset and shaping mismatches.** Native shaping can return byte, scalar or cluster indexes. Normalize at the boundary and test surrogate pairs, ZWJ sequences, flags, combining marks, tab columns, RTL/LTR boundaries and replaced text. Native fonts and line layout can differ by platform. Pin fonts for pixel comparisons and compare semantic results across default hosts.
- **Documentation and observed behavior diverge.** Treat the pinned implementation and its tests as the behavior baseline. Preserve the BlockWrapper right endpoint case. Distinguish source-visible policies from guarantees, especially surprising results in host geometry or after destruction. For example, `update` clips explicit scroll effects against `this.state` before assigning the new view state. Include a differential case for a scroll effect past the old end in the same batch as an append. Main includes changes after the npm release tag, so keep the test oracle and port pinned together.
- **Update identity and layout cycles.** Improper recomputation changes `ViewUpdate` flags, cursor affinity and scroll anchoring and may invalidate IME nodes. Test synchronous layout queries, reentrancy, measure deduplication/deferment, resize/font changes, and redraw callback order. Test widget reuse plus removal after a successful in-place update. Seed incremental render tests and persist failing seeds. Upstream has randomized decoration and replace-all tests.
- **Direct coverage gaps.** The pinned suite has no dedicated test files for layer reconciliation, themes, gutters, panels or dialogs. Add focused cases for layer ordering/reuse, CSS theme precedence and nonce, root migration, gutter/panel occlusion and asynchronous tooltip updates. Add targeted tests for nested ancestor scroll and covered margins, snapshot mapping, giant-height scaling, empty and hidden block boundaries, print transitions, and distinct editor instances. Some behaviors have indirect draw or hover coverage.
- **Environment coverage.** Browser-only layout, selection and IME cannot be certified by pure snapshots. Run the later Melange port on Chromium, Firefox and WebKit, with explicit mobile scenarios for iOS and Android. Run the native renderer with real shaping, accessibility and input backends on supported targets. On both, add large-document and long-line probes that check work remains proportional to visible/changed content.

## Appendix: upstream test cases

Names below come from registering the original suites with test callbacks left unexecuted. Generated bidi cases are expanded. Each case links to its registration line.

### [test-heightmap.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts) (24)


**HeightMap**

- starts empty [L14](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L14)
- grows to match the document [L29](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L29)
- separates lines with decorations on them [L43](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L43)
- ignores irrelevant decorations [L51](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L51)
- drops decorations from the tree when they are deleted [L59](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L59)
- updates the length of replaced decorations for changes [L67](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L67)
- stores information about block widgets [L75](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L75)
- stores information about block ranges [L90](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L90)
- handles empty lines correctly [L104](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L104)
- joins ranges [L114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L114)
- joins lines [L122](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L122)
- materializes lines for measured heights [L134](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L134)
- doesn't set the heightChanged flag for small within-line replacements [L142](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L142)
- can update lines across the tree [L152](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L152)
- balances a big tree [L167](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L167)
- can handle inserting a line break [L185](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L185)
- can handle insertion in the middle of a line [L196](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L196)
- properly shrinks gaps when partially replaced [L206](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L206)


**HeightMap / blockAt**

- finds blocks in a gap [L216](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L216)
- finds blocks in lines [L230](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L230)
- finds widget blocks [L245](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L245)


**HeightMap / lineAt**

- finds lines in gaps [L272](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L272)
- finds lines in lines [L289](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L289)
- includes adjacent widgets in lines [L302](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L302)

### [webtest-bidi.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts) (136)


**bidi / LTR context**

- codemirror [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كودالمرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- codeمرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- الشفرةmirror [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- codeمرآةabc [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كود1234المرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كودabcالمرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كو, [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- code123مرآة157abc [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- &#32; foo &#32; [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- &#32; مرآة &#32; [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ab12-34%م [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- م1234%bc [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ر12:34ر [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- xyאהxyאהxyאהxyאהxyאהxyאהxyאה [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ab مرآة10 cde 20مرآة! [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- (ء)و) [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ((\[^ء-ي\]|^)و) [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ء(و) [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- \[foo(barء)\] [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)


**bidi / LTR motion**

- codemirror forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codemirror backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودالمرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودالمرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- الشفرةmirror forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- الشفرةmirror backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآةabc forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآةabc backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كود1234المرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كود1234المرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودabcالمرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودabcالمرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كو, forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كو, backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- code123مرآة157abc forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- code123مرآة157abc backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; foo   forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; foo   backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; مرآة   forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; مرآة   backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab12-34%م forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab12-34%م backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- م1234%bc forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- م1234%bc backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ر12:34ر forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ر12:34ر backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- xyאהxyאהxyאהxyאהxyאהxyאהxyאה forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- xyאהxyאהxyאהxyאהxyאהxyאהxyאה backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab مرآة10 cde 20مرآة! forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab مرآة10 cde 20مرآة! backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- (ء)و) forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- (ء)و) backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ((\[^ء-ي\]|^)و) forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ((\[^ء-ي\]|^)و) backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ء(و) forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ء(و) backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- \[foo(barء)\] forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- \[foo(barء)\] backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- handles extending characters [L103](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L103)
- handles a misplaced non-joiner without going in a loop [L114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L114)


**bidi / RTL context**

- codemirror [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كودالمرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- codeمرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- الشفرةmirror [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- codeمرآةabc [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كود1234المرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كودabcالمرآة [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- كو, [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- code123مرآة157abc [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- &#32; foo &#32; [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- &#32; مرآة &#32; [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ab12-34%م [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- م1234%bc [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ر12:34ر [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- xyאהxyאהxyאהxyאהxyאהxyאהxyאה [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ab مرآة10 cde 20مرآة! [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- (ء)و) [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ((\[^ء-ي\]|^)و) [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- ء(و) [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)
- \[foo(barء)\] [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L72)


**bidi / RTL motion**

- codemirror forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codemirror backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودالمرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودالمرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- الشفرةmirror forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- الشفرةmirror backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآةabc forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- codeمرآةabc backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كود1234المرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كود1234المرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودabcالمرآة forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كودabcالمرآة backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كو, forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- كو, backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- code123مرآة157abc forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- code123مرآة157abc backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; foo   forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; foo   backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; مرآة   forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- &#32; مرآة   backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab12-34%م forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab12-34%م backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- م1234%bc forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- م1234%bc backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ر12:34ر forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ر12:34ر backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- xyאהxyאהxyאהxyאהxyאהxyאהxyאה forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- xyאהxyאהxyאהxyאהxyאהxyאהxyאה backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab مرآة10 cde 20مرآة! forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ab مرآة10 cde 20مرآة! backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- (ء)و) forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- (ء)و) backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ((\[^ء-ي\]|^)و) forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ((\[^ء-ي\]|^)و) backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ء(و) forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- ء(و) backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- \[foo(barء)\] forward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- \[foo(barء)\] backward [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L80)
- handles extending characters [L103](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L103)
- handles a misplaced non-joiner without going in a loop [L114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L114)


**bidi**

- properly handles isolates in RTL [L163](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L163)
- properly handles isolates in LTR [L168](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L168)
- properly handles isolates in RTL text in LTR context [L173](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L173)
- handles LTR isolates in nested numerals [L178](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L178)
- handles RTL isolates in nested numerals [L183](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L183)
- works for multiple isolates [L188](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L188)
- handles multiple isolates in a row [L193](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L193)
- supports nested isolates [L198](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L198)
- includes isolates at the end of spans in the base direction [L205](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L205)
- normalizes neutrals between isolates [L210](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L210)
- matches brackets across isolates [L215](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L215)
- resolves auto isolates as a whole [L220](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L220)

### [webtest-composition.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts) (30)


**Composition**

- supports composition on an empty line [L79](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L79)
- supports composition at end of line in existing node [L88](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L88)
- supports composition at end of line in a new node [L97](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L97)
- supports composition at start of line in a new node [L105](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L105)
- supports composition inside existing text [L116](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L116)
- can deal with Android-style newline-after-composition [L126](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L126)
- handles replacement of existing words [L140](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L140)
- doesn't get interrupted by changes in decorations [L149](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L149)
- works inside highlighted text [L157](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L157)
- can handle compositions spanning multiple tokens [L166](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L166)
- doesn't overwrite widgets next to the composition [L179](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L179)
- works for composition in the middle of a mark [L190](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L190)
- works when composition rewraps the middle of a mark [L201](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L201)
- cancels composition when a change fully overlaps with it [L220](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L220)
- cancels composition when a change partially overlaps with it [L228](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L228)
- cancels composition when a change happens inside of it [L236](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L236)
- doesn't cancel composition when a change happens elsewhere [L244](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L244)
- doesn't cancel composition when the composition is moved into a new line [L254](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L254)
- doesn't cancel composition when a line break is inserted in front of it [L264](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L264)
- works before a block widget [L274](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L274)
- properly handles line break insertion at end of composition [L283](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L283)
- can handle browsers inserting new wrapper nodes around the composition [L291](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L291)
- can handle siblings being moved into a new wrapper [L302](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L302)
- doesn't cancel composition when a newline is added immediately in front [L315](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L315)
- handles compositions rapidly following each other [L325](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L325)
- applies compositions at secondary cursors [L348](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L348)
- applies compositions at secondary cursors even when the change is before the cursor [L358](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L358)
- doesn't try to apply multi-cursor composition in a single node [L368](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L368)
- can handle IME merging spans [L377](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L377)
- can handle IME extending text nodes [L404](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L404)

### [webtest-coords.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts) (31)


**EditorView coords**

- can find coordinates for simple text [L30](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L30)
- can find coordinates in text scrolled into view horizontally [L40](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L40)
- can find coordinates in decorated text [L49](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L49)
- can find coordinates in line-wrapped text [L60](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L60)
- returns the proper position for coordinates past the end of a wrapped line [L68](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L68)
- can find coordinates in decorated line-wrapped text [L74](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L74)
- can find coordinates in RTL text [L88](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L88)
- can find coordinates in bidi text [L104](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L104)
- can find coordinates in wrapped bidi text [L117](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L117)
- takes coordinates before side=1 widgets [L138](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L138)
- takes coordinates after side=-1 widgets [L150](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L150)
- respects sides for widgets wrapped in marks [L162](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L162)
- takes coordinates between widgets [L177](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L177)
- takes coordinates before side=1 block widgets [L190](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L190)
- takes coordinates after side=-1 block widgets [L204](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L204)
- takes coordinates around non-inclusive block widgets [L218](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L218)
- takes proper coordinates for elements on decoration boundaries [L226](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L226)
- can find coordinates around a side=1 block widget [L232](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L232)
- can find coordinates around a side=-1 block widget [L240](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L240)
- can handle positions between non-uniform lines [L248](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L248)
- can handle coordinates above small text in a non-uniform line [L255](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L255)


**coordsForChar**

- returns reasonable coords [L267](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L267)
- returns null for non-rendered characters [L280](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L280)
- returns proper rectangles in right-to-left text [L287](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L287)
- doesn't include space taken up by widgets [L295](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L295)
- returns positions for wrap points [L308](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L308)
- works in right-to-left text [L323](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L323)
- returns the outside of the line points out of a non-dominant span at line end/start (LTR) [L337](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L337)
- returns the outside of the line points out of a non-dominant span at line end/start (RTL) [L345](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L345)
- can handle nested elements with direction breaks [L353](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L353)
- doesn't crash on non-rendered content [L359](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L359)

### [webtest-direction.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts) (2)


**EditorView text direction**

- notices the text direction [L7](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts#L7)
- can compute direction per-line [L13](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts#L13)

### [webtest-domchange.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts) (27)


**DOM changes**

- notices text changes [L11](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L11)
- handles browser enter behavior [L18](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L18)
- supports deleting lines [L26](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L26)
- can deal with large insertions [L33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L33)
- properly handles selection for ambiguous backspace [L42](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L42)
- notices text changes at the end of a long document [L52](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L52)
- handles replacing a selection with a prefix of itself [L59](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L59)
- handles replacing a selection with a suffix of itself [L67](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L67)
- handles replacing a selection with a prefix of itself and something else [L75](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L75)
- handles replacing a selection with a suffix of itself and something else [L83](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L83)
- handles replacing a selection with new content that shares a prefix and a suffix [L91](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L91)
- handles appending [L99](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L99)
- handles deleting the first line and the newline after it [L107](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L107)
- handles deleting a line with an empty line after it [L114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L114)
- doesn't drop collapsed text [L121](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L121)
- preserves text nodes when edited in the middle [L133](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L133)
- preserves text nodes when edited at the start [L140](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L140)
- preserves text nodes when edited at the end [L147](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L147)
- doesn't insert newlines for block widgets [L154](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L154)
- correctly handles changes ending on a widget [L169](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L169)
- calls input handlers [L187](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L187)
- ignores dom-changes in read-only mode [L197](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L197)
- can handle crlf insertion [L205](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L205)
- works when line breaks are multiple characters [L215](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L215)
- doesn't insert a newline after a block widget [L225](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L225)
- can repair attributes on lines [L237](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L237)
- can repair attributes on marks [L247](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L247)

### [webtest-draw-decoration.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts) (97)


**EditorView decoration**

- renders tag names [L49](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L49)
- renders attributes [L55](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L55)
- updates for added decorations [L63](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L63)
- updates for removed decorations [L74](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L74)
- doesn't update DOM that doesn't need to change [L82](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L82)
- nests decoration elements [L90](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L90)
- drops entirely deleted decorations [L102](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L102)
- doesn't merge separate decorations [L108](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L108)
- merges joined decorations [L115](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L115)
- properly joins decorations when partially reusing them [L122](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L122)
- keeps identical but separate decorations separate [L135](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L135)
- merges stacked decorations [L142](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L142)
- keeps decorations together when deleting inside of them [L151](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L151)
- does merge recreated decorations [L158](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L158)
- breaks high-precedence ranges for low-precedence wrappers [L168](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L168)
- draws outer decorations around others [L178](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L178)
- properly updates the viewport gap when changes fall inside it [L189](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L189)
- reuses mark nodes [L202](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L202)
- doesn't get confused by marked sections that don't draw anything [L211](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L211)
- properly handles random decorations and changes [L222](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L222)


**EditorView decoration / widget**

- draws widgets [L292](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L292)
- supports editing around widgets [L301](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L301)
- compares widgets with their eq method [L308](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L308)
- notices replaced replacement decorations [L318](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L318)
- allows replacements to shadow inner replacements [L325](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L325)
- doesn't consider different widgets types equivalent [L333](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L333)
- orders widgets by side [L343](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L343)
- places the cursor based on side [L354](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L354)
- preserves widgets alongside edits regardless of side [L367](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L367)
- reuses widgets on empty lines [L376](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L376)
- can update widgets in an empty document [L383](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L383)
- doesn't duplicate widgets on line splitting [L389](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L389)
- can remove widgets at the end of a line [L395](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L395)
- can wrap widgets in marks [L401](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L401)
- includes negative-side widgets in marks that end at their position [L419](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L419)
- includes positive-side widgets in marks that start at their position [L425](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L425)
- wraps widgets even when the mark starts at the same offset [L431](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L431)
- merges text around a removed widget [L443](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L443)
- draws buffers around widgets [L449](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L449)
- doesn't draw unnecessary buffers between adjacent widgets [L454](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L454)
- doesn't wrap buffers at the start of a mark in the mark [L460](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L460)
- puts a buffer in front of widgets spanned by marks [L465](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L465)
- reuses buffers on redraw [L473](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L473)
- calls the destroy method on destroyed widgets [L481](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L481)
- calls the destroy method widgets when the editor is destroyed [L494](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L494)
- calls destroy on updated widgets [L504](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L504)
- can show inline and block widgets next to each other after a position [L517](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L517)
- can show inline and block widgets next to each other before a position [L531](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L531)
- updates widgets when appropriate [L545](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L545)


**EditorView decoration / replaced**

- omits replaced content [L566](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L566)
- can replace across lines [L571](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L571)
- draws replacement widgets [L577](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L577)
- can handle multiple overlapping replaced ranges [L582](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L582)
- allows splitting a replaced range [L588](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L588)
- allows replacing a single replaced range with two adjacent ones [L597](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L597)
- can handle changes inside replaced content [L607](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L607)
- preserves selection endpoints inside replaced ranges [L613](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L613)
- draws buffers around replacements [L627](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L627)
- properly handles marks growing to include replaced ranges [L634](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L634)
- covers block ranges at the end of a replaced range [L644](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L644)
- raises errors for replacing decorations from plugins if they cross lines [L652](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L652)
- doesn't get confused by replaced ranges changing length [L663](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L663)


**EditorView decoration / line attributes**

- adds line attributes [L687](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L687)
- updates when line attributes are added [L692](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L692)
- updates when line attributes are removed [L701](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L701)
- handles line joining properly [L709](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L709)
- handles line splitting properly [L715](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L715)
- can handle insertion [L721](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L721)


**EditorView decoration / block widgets**

- draws block widgets in the right place [L756](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L756)
- adds widgets when they appear [L761](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L761)
- removes widgets when they vanish [L767](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L767)
- draws block ranges [L774](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L774)
- can add widgets at the end and start of the doc [L779](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L779)
- can add widgets around inner lines [L785](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L785)
- can replace an empty line with a range [L791](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L791)
- can put a block range in the middle of a line [L796](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L796)
- can draw a block range that partially overlaps with a collapsed range [L805](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L805)
- doesn't redraw unchanged widgets [L812](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L812)
- does redraw changed widgets [L825](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L825)
- allows splitting a block widget [L834](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L834)
- block replacements cover inline widgets but not block widgets on their sides [L843](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L843)
- block replacements cover inline replacements at their sides [L853](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L853)
- doesn't draw replaced lines even when decorated [L862](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L862)
- draws lines around non-inclusive block widgets [L870](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L870)
- raises an error when providing block widgets from plugins [L879](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L879)


**EditorView decoration / block wrappers**

- can wrap a line [L917](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L917)
- can wrap multiple lines [L922](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L922)
- only takes effect at the start of a line [L927](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L927)
- can nest wrappers [L932](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L932)
- uses precedence to determine nesting order [L939](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L939)
- uses rank to determine nesting order within a source [L947](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L947)
- doesn't join individual wrappers [L956](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L956)
- can handle changes in wrappers [L961](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L961)
- can handle replacements at end of wrappers [L967](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L967)
- can skip large distances correctly [L973](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L973)
- represents wrapper padding and borders as ghost widgets [L981](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L981)
- properly measures nested wrapper padding [L1003](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L1003)

### [webtest-draw.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts) (27)


**EditorView drawing**

- follows updates to the document [L35](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L35)
- works in multiple lines [L46](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L46)
- can split a line [L62](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L62)
- redraws lazily [L68](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L68)
- notices the doc needs to be redrawn when only inserting empty lines [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L80)
- draws BR nodes on empty lines [L86](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L86)
- only draws visible content [L95](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L95)
- scrolls the selection into view when asked [L110](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L110)
- can scroll ranges into view [L120](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L120)
- keeps a drawn area around selection ends [L142](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L142)
- can handle replace-all like events [L152](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L152)
- can replace across line boundaries [L164](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L164)
- can handle deleting a line's content [L170](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L170)
- can insert blank lines at the end of the document [L176](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L176)
- can handle deleting the end of a line [L182](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L182)
- correctly handles very complicated transactions [L189](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L189)
- notices it is added to the DOM even if initially detached [L218](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L218)
- hides parts of long lines that are horizontally out of view [L229](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L229)
- stabilizes the scroll position in the middle [L245](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L245)
- stabilizes the scroll position at the end [L253](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L253)
- doesn't overcompensate scroll position for poorly estimated height [L261](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L261)
- hides parts of long lines that are vertically out of view [L287](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L287)
- properly attaches styles in shadow roots [L308](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L308)
- allows editor attributes to override each other [L320](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L320)
- updates height info when a widget changes size [L329](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L329)
- reuses line nodes [L347](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L347)
- splits long stretches of text into chunks [L359](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L359)

### [webtest-events.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts) (7)


**EditorView events**

- runs built-in handlers [L19](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L19)
- runs custom handlers [L25](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L25)
- runs handlers in the right order [L32](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L32)
- stops running handlers on handled events [L43](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L43)
- runs observers before handlers [L53](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L53)
- can dynamically change event handlers [L63](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L63)
- runs handlers with this bound to the plugin [L80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L80)

### [webtest-extension.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts) (6)


**EditorView extension**

- calls update when the viewport changes [L7](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L7)
- calls update on plugins [L33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L33)
- allows content attributes to be changed through effects [L54](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L54)
- allows editor attributes to be changed through effects [L59](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L59)
- redraws the view when phrases change [L65](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L65)
- supports plugins with arguments [L83](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L83)

### [webtest-hover.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts) (4)


**hoverTooltip**

- renders one tooltip view in container [L57](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L57)
- renders two tooltip views in container [L64](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L64)
- adds tooltip view if mouse moves into the range [L72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L72)
- removes tooltip view if mouse moves outside of the range [L85](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L85)

### [webtest-motion.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts) (2)


**EditorView selection**

- can read the DOM selection [L33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts#L33)
- syncs the DOM selection with the editor selection [L56](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts#L56)

