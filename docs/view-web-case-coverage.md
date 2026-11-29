# CodeMirror View 6.44.2 web case coverage

Pinned upstream commit `139478818ccfd18b2625d3b6a7e5449087065225`. The 24 Node HeightMap cases are tracked separately in the [parity matrix](parity-matrix.md).

The 271 adaptations run through deterministic native and Melange/Node models or through synthetic input and DOM mutations in Chromium. The 98 direct cases run in Chromium. The table uses the same classifications as the machine-readable ledger.

| Upstream file | Adapted | Chromium | Blocked | Total |
| --- | ---: | ---: | ---: | ---: |
| `webtest-bidi.ts` | 96 | 40 | 0 | 136 |
| `webtest-composition.ts` | 30 | 0 | 0 | 30 |
| `webtest-coords.ts` | 0 | 31 | 0 | 31 |
| `webtest-direction.ts` | 0 | 2 | 0 | 2 |
| `webtest-domchange.ts` | 27 | 0 | 0 | 27 |
| `webtest-draw-decoration.ts` | 91 | 6 | 0 | 97 |
| `webtest-draw.ts` | 14 | 13 | 0 | 27 |
| `webtest-events.ts` | 7 | 0 | 0 | 7 |
| `webtest-extension.ts` | 6 | 0 | 0 | 6 |
| `webtest-hover.ts` | 0 | 4 | 0 | 4 |
| `webtest-motion.ts` | 0 | 2 | 0 | 2 |
| **Total** | 271 | 98 | 0 | 369 |

Line numbers and titles follow the pinned upstream manifest.
The [machine-readable ledger](../test/oracle/codemirror-ocaml-coverage.json)
records these same outcomes by upstream case ID and includes the separate
HeightMap suite.

## webtest-bidi.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-bidi.ts)
 · [`bidi_cursor/bidi_upstream_cases.ml`](../test/upstream/view/bidi_cursor/bidi_upstream_cases.ml)

The 40 context cases use live browser `offsetLeft` values in [the Chromium suite](../test/upstream/view/bidi_browser/browser_bidi.ml). On macOS Chromium 154, upstream's Al Bayan font gives some adjacent Arabic glyphs the same coordinate. The suite uses Tahoma at 16px and requires distinct offsets before comparing the order.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 72 | Chromium | bidi LTR context&#160;&#160;&#160;foo&#160;&#160; |
| 72 | Chromium | bidi LTR context&#160;&#160;&#160;مرآة&#160;&#160; |
| 72 | Chromium | bidi LTR context (([^ء-ي]&#124;^)و) |
| 72 | Chromium | bidi LTR context (ء)و) |
| 72 | Chromium | bidi LTR context [foo(barء)] |
| 72 | Chromium | bidi LTR context ab مرآة10 cde 20مرآة! |
| 72 | Chromium | bidi LTR context ab12-34%م |
| 72 | Chromium | bidi LTR context code123مرآة157abc |
| 72 | Chromium | bidi LTR context codemirror |
| 72 | Chromium | bidi LTR context codeمرآة |
| 72 | Chromium | bidi LTR context codeمرآةabc |
| 72 | Chromium | bidi LTR context xyאהxyאהxyאהxyאהxyאהxyאהxyאה |
| 72 | Chromium | bidi LTR context ء(و) |
| 72 | Chromium | bidi LTR context الشفرةmirror |
| 72 | Chromium | bidi LTR context ر12:34ر |
| 72 | Chromium | bidi LTR context كو, |
| 72 | Chromium | bidi LTR context كود1234المرآة |
| 72 | Chromium | bidi LTR context كودabcالمرآة |
| 72 | Chromium | bidi LTR context كودالمرآة |
| 72 | Chromium | bidi LTR context م1234%bc |
| 72 | Chromium | bidi RTL context&#160;&#160;&#160;foo&#160;&#160; |
| 72 | Chromium | bidi RTL context&#160;&#160;&#160;مرآة&#160;&#160; |
| 72 | Chromium | bidi RTL context (([^ء-ي]&#124;^)و) |
| 72 | Chromium | bidi RTL context (ء)و) |
| 72 | Chromium | bidi RTL context [foo(barء)] |
| 72 | Chromium | bidi RTL context ab مرآة10 cde 20مرآة! |
| 72 | Chromium | bidi RTL context ab12-34%م |
| 72 | Chromium | bidi RTL context code123مرآة157abc |
| 72 | Chromium | bidi RTL context codemirror |
| 72 | Chromium | bidi RTL context codeمرآة |
| 72 | Chromium | bidi RTL context codeمرآةabc |
| 72 | Chromium | bidi RTL context xyאהxyאהxyאהxyאהxyאהxyאהxyאה |
| 72 | Chromium | bidi RTL context ء(و) |
| 72 | Chromium | bidi RTL context الشفرةmirror |
| 72 | Chromium | bidi RTL context ر12:34ر |
| 72 | Chromium | bidi RTL context كو, |
| 72 | Chromium | bidi RTL context كود1234المرآة |
| 72 | Chromium | bidi RTL context كودabcالمرآة |
| 72 | Chromium | bidi RTL context كودالمرآة |
| 72 | Chromium | bidi RTL context م1234%bc |
| 80 | Adapted | bidi LTR motion&#160;&#160;&#160;foo&#160;&#160;&#160;backward |
| 80 | Adapted | bidi LTR motion&#160;&#160;&#160;foo&#160;&#160;&#160;forward |
| 80 | Adapted | bidi LTR motion&#160;&#160;&#160;مرآة&#160;&#160;&#160;backward |
| 80 | Adapted | bidi LTR motion&#160;&#160;&#160;مرآة&#160;&#160;&#160;forward |
| 80 | Adapted | bidi LTR motion (([^ء-ي]&#124;^)و) backward |
| 80 | Adapted | bidi LTR motion (([^ء-ي]&#124;^)و) forward |
| 80 | Adapted | bidi LTR motion (ء)و) backward |
| 80 | Adapted | bidi LTR motion (ء)و) forward |
| 80 | Adapted | bidi LTR motion [foo(barء)] backward |
| 80 | Adapted | bidi LTR motion [foo(barء)] forward |
| 80 | Adapted | bidi LTR motion ab مرآة10 cde 20مرآة! backward |
| 80 | Adapted | bidi LTR motion ab مرآة10 cde 20مرآة! forward |
| 80 | Adapted | bidi LTR motion ab12-34%م backward |
| 80 | Adapted | bidi LTR motion ab12-34%م forward |
| 80 | Adapted | bidi LTR motion code123مرآة157abc backward |
| 80 | Adapted | bidi LTR motion code123مرآة157abc forward |
| 80 | Adapted | bidi LTR motion codemirror backward |
| 80 | Adapted | bidi LTR motion codemirror forward |
| 80 | Adapted | bidi LTR motion codeمرآة backward |
| 80 | Adapted | bidi LTR motion codeمرآة forward |
| 80 | Adapted | bidi LTR motion codeمرآةabc backward |
| 80 | Adapted | bidi LTR motion codeمرآةabc forward |
| 80 | Adapted | bidi LTR motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה backward |
| 80 | Adapted | bidi LTR motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה forward |
| 80 | Adapted | bidi LTR motion ء(و) backward |
| 80 | Adapted | bidi LTR motion ء(و) forward |
| 80 | Adapted | bidi LTR motion الشفرةmirror backward |
| 80 | Adapted | bidi LTR motion الشفرةmirror forward |
| 80 | Adapted | bidi LTR motion ر12:34ر backward |
| 80 | Adapted | bidi LTR motion ر12:34ر forward |
| 80 | Adapted | bidi LTR motion كو, backward |
| 80 | Adapted | bidi LTR motion كو, forward |
| 80 | Adapted | bidi LTR motion كود1234المرآة backward |
| 80 | Adapted | bidi LTR motion كود1234المرآة forward |
| 80 | Adapted | bidi LTR motion كودabcالمرآة backward |
| 80 | Adapted | bidi LTR motion كودabcالمرآة forward |
| 80 | Adapted | bidi LTR motion كودالمرآة backward |
| 80 | Adapted | bidi LTR motion كودالمرآة forward |
| 80 | Adapted | bidi LTR motion م1234%bc backward |
| 80 | Adapted | bidi LTR motion م1234%bc forward |
| 80 | Adapted | bidi RTL motion&#160;&#160;&#160;foo&#160;&#160;&#160;backward |
| 80 | Adapted | bidi RTL motion&#160;&#160;&#160;foo&#160;&#160;&#160;forward |
| 80 | Adapted | bidi RTL motion&#160;&#160;&#160;مرآة&#160;&#160;&#160;backward |
| 80 | Adapted | bidi RTL motion&#160;&#160;&#160;مرآة&#160;&#160;&#160;forward |
| 80 | Adapted | bidi RTL motion (([^ء-ي]&#124;^)و) backward |
| 80 | Adapted | bidi RTL motion (([^ء-ي]&#124;^)و) forward |
| 80 | Adapted | bidi RTL motion (ء)و) backward |
| 80 | Adapted | bidi RTL motion (ء)و) forward |
| 80 | Adapted | bidi RTL motion [foo(barء)] backward |
| 80 | Adapted | bidi RTL motion [foo(barء)] forward |
| 80 | Adapted | bidi RTL motion ab مرآة10 cde 20مرآة! backward |
| 80 | Adapted | bidi RTL motion ab مرآة10 cde 20مرآة! forward |
| 80 | Adapted | bidi RTL motion ab12-34%م backward |
| 80 | Adapted | bidi RTL motion ab12-34%م forward |
| 80 | Adapted | bidi RTL motion code123مرآة157abc backward |
| 80 | Adapted | bidi RTL motion code123مرآة157abc forward |
| 80 | Adapted | bidi RTL motion codemirror backward |
| 80 | Adapted | bidi RTL motion codemirror forward |
| 80 | Adapted | bidi RTL motion codeمرآة backward |
| 80 | Adapted | bidi RTL motion codeمرآة forward |
| 80 | Adapted | bidi RTL motion codeمرآةabc backward |
| 80 | Adapted | bidi RTL motion codeمرآةabc forward |
| 80 | Adapted | bidi RTL motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה backward |
| 80 | Adapted | bidi RTL motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה forward |
| 80 | Adapted | bidi RTL motion ء(و) backward |
| 80 | Adapted | bidi RTL motion ء(و) forward |
| 80 | Adapted | bidi RTL motion الشفرةmirror backward |
| 80 | Adapted | bidi RTL motion الشفرةmirror forward |
| 80 | Adapted | bidi RTL motion ر12:34ر backward |
| 80 | Adapted | bidi RTL motion ر12:34ر forward |
| 80 | Adapted | bidi RTL motion كو, backward |
| 80 | Adapted | bidi RTL motion كو, forward |
| 80 | Adapted | bidi RTL motion كود1234المرآة backward |
| 80 | Adapted | bidi RTL motion كود1234المرآة forward |
| 80 | Adapted | bidi RTL motion كودabcالمرآة backward |
| 80 | Adapted | bidi RTL motion كودabcالمرآة forward |
| 80 | Adapted | bidi RTL motion كودالمرآة backward |
| 80 | Adapted | bidi RTL motion كودالمرآة forward |
| 80 | Adapted | bidi RTL motion م1234%bc backward |
| 80 | Adapted | bidi RTL motion م1234%bc forward |
| 103 | Adapted | bidi LTR motion handles extending characters |
| 103 | Adapted | bidi RTL motion handles extending characters |
| 114 | Adapted | bidi LTR motion handles a misplaced non-joiner without going in a loop |
| 114 | Adapted | bidi RTL motion handles a misplaced non-joiner without going in a loop |
| 163 | Adapted | bidi properly handles isolates in RTL |
| 168 | Adapted | bidi properly handles isolates in LTR |
| 173 | Adapted | bidi properly handles isolates in RTL text in LTR context |
| 178 | Adapted | bidi handles LTR isolates in nested numerals |
| 183 | Adapted | bidi handles RTL isolates in nested numerals |
| 188 | Adapted | bidi works for multiple isolates |
| 193 | Adapted | bidi handles multiple isolates in a row |
| 198 | Adapted | bidi supports nested isolates |
| 205 | Adapted | bidi includes isolates at the end of spans in the base direction |
| 210 | Adapted | bidi normalizes neutrals between isolates |
| 215 | Adapted | bidi matches brackets across isolates |
| 220 | Adapted | bidi resolves auto isolates as a whole |

## webtest-composition.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-composition.ts)

The [retained Chromium fixture](../test/melange/browser_editor_input.ml) drives
real DOM text mutations and selection with synthetic composition events. The
[fake host](../test/upstream/view/editor_input/editor_input_cases.ml) adapts
16 cases to normalized edits and State transactions (lines 79, 88, 97, 105,
116, 126, 140, 244, 254, 264, 283, 315, 325, 348, 358 and 368). The four
fake-host-only cases lack DOM retention assertions through line changes.
The 11 decorated composition cases assert text and ancestor identity, live
focus node and offset, and final editor content. They use an input event to
drain the browser's mutation observer and observe the OCaml input lifecycle.
Eight of the 11 failed on the retained host before composition ancestry adoption.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 79 | Chromium EditorView | Composition supports composition on an empty line |
| 88 | Chromium EditorView | Composition supports composition at end of line in existing node |
| 97 | Chromium EditorView | Composition supports composition at end of line in a new node |
| 105 | Chromium EditorView | Composition supports composition at start of line in a new node |
| 116 | Chromium EditorView | Composition supports composition inside existing text |
| 126 | Chromium EditorView | Composition can deal with Android-style newline-after-composition |
| 140 | Chromium EditorView | Composition handles replacement of existing words |
| 149 | Chromium EditorView | Composition doesn't get interrupted by changes in decorations |
| 157 | Chromium EditorView | Composition works inside highlighted text |
| 166 | Chromium EditorView | Composition can handle compositions spanning multiple tokens |
| 179 | Chromium EditorView | Composition doesn't overwrite widgets next to the composition |
| 190 | Chromium EditorView | Composition works for composition in the middle of a mark |
| 201 | Chromium EditorView | Composition works when composition rewraps the middle of a mark |
| 220 | Chromium EditorView | Composition cancels composition when a change fully overlaps with it |
| 228 | Chromium EditorView | Composition cancels composition when a change partially overlaps with it |
| 236 | Chromium EditorView | Composition cancels composition when a change happens inside of it |
| 244 | Chromium EditorView | Composition doesn't cancel composition when a change happens elsewhere |
| 254 | Fake host only | Composition doesn't cancel composition when the composition is moved into a new line |
| 264 | Fake host only | Composition doesn't cancel composition when a line break is inserted in front of it |
| 274 | Chromium EditorView | Composition works before a block widget |
| 283 | Fake host only | Composition properly handles line break insertion at end of composition |
| 291 | Chromium EditorView | Composition can handle browsers inserting new wrapper nodes around the composition |
| 302 | Chromium EditorView | Composition can handle siblings being moved into a new wrapper |
| 315 | Fake host only | Composition doesn't cancel composition when a newline is added immediately in front |
| 325 | Chromium EditorView | Composition handles compositions rapidly following each other |
| 348 | Chromium EditorView | Composition applies compositions at secondary cursors |
| 358 | Chromium EditorView | Composition applies compositions at secondary cursors even when the change is before the cursor |
| 368 | Chromium EditorView | Composition doesn't try to apply multi-cursor composition in a single node |
| 377 | Chromium EditorView | Composition can handle IME merging spans |
| 404 | Chromium EditorView | Composition can handle IME extending text nodes |

## webtest-coords.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-coords.ts)
 · [`browser_coordinates.ml`](../test/upstream/view/browser_coordinates/browser_coordinates.ml)
 · [`melange/browser_editor_render.ml`](../test/melange/browser_editor_render.ml)

Uses real glyph boxes, browser hit testing, wrapping, bidi layout and inline widget measurements. The non-rendered content case mounts a hidden browser container.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 30 | Chromium | EditorView coords can find coordinates for simple text |
| 40 | Chromium | EditorView coords can find coordinates in text scrolled into view horizontally |
| 49 | Chromium | EditorView coords can find coordinates in decorated text |
| 60 | Chromium | EditorView coords can find coordinates in line-wrapped text |
| 68 | Chromium | EditorView coords returns the proper position for coordinates past the end of a wrapped line |
| 74 | Chromium | EditorView coords can find coordinates in decorated line-wrapped text |
| 88 | Chromium | EditorView coords can find coordinates in RTL text |
| 104 | Chromium | EditorView coords can find coordinates in bidi text |
| 117 | Chromium | EditorView coords can find coordinates in wrapped bidi text |
| 138 | Chromium | EditorView coords takes coordinates before side=1 widgets |
| 150 | Chromium | EditorView coords takes coordinates after side=-1 widgets |
| 162 | Chromium | EditorView coords respects sides for widgets wrapped in marks |
| 177 | Chromium | EditorView coords takes coordinates between widgets |
| 190 | Chromium | EditorView coords takes coordinates before side=1 block widgets |
| 204 | Chromium | EditorView coords takes coordinates after side=-1 block widgets |
| 218 | Chromium | EditorView coords takes coordinates around non-inclusive block widgets |
| 226 | Chromium | EditorView coords takes proper coordinates for elements on decoration boundaries |
| 232 | Chromium | EditorView coords can find coordinates around a side=1 block widget |
| 240 | Chromium | EditorView coords can find coordinates around a side=-1 block widget |
| 248 | Chromium | EditorView coords can handle positions between non-uniform lines |
| 255 | Chromium | EditorView coords can handle coordinates above small text in a non-uniform line |
| 267 | Chromium | coordsForChar returns reasonable coords |
| 280 | Chromium | coordsForChar returns null for non-rendered characters |
| 287 | Chromium | coordsForChar returns proper rectangles in right-to-left text |
| 295 | Chromium | coordsForChar doesn't include space taken up by widgets |
| 308 | Chromium | coordsForChar returns positions for wrap points |
| 323 | Chromium | coordsForChar works in right-to-left text |
| 337 | Chromium | coordsForChar returns the outside of the line points out of a non-dominant span at line end/start (LTR) |
| 345 | Chromium | coordsForChar returns the outside of the line points out of a non-dominant span at line end/start (RTL) |
| 353 | Chromium | coordsForChar can handle nested elements with direction breaks |
| 359 | Chromium | coordsForChar doesn't crash on non-rendered content |

## webtest-direction.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-direction.ts)
 · [`browser_coordinates.ml`](../test/upstream/view/browser_coordinates/browser_coordinates.ml)

Requires computed editor and per-line CSS direction.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 7 | Chromium | EditorView text direction notices the text direction |
| 13 | Chromium | EditorView text direction can compute direction per-line |

## webtest-domchange.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-domchange.ts)

The [Chromium DOM reader fixture](../test/melange/browser_dom_reader.ml)
executes all 27 scenarios through real mutations, retained rendering, and
shared State transactions. The [retained Chromium fixture](../test/melange/browser_editor_input.ml)
also drives the production host listeners for the EditorView rows. The
[fake host](../test/upstream/view/editor_input/editor_input_cases.ml) covers
State and selection assertions at lines 11, 18, 26, 33, 42, 52, 59, 67, 75,
83, 91, 99, 107, 114, 187, 197, 205 and 215.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 11 | Chromium EditorView and reader | DOM changes notices text changes |
| 18 | Chromium EditorView and reader | DOM changes handles browser enter behavior |
| 26 | Chromium EditorView and reader | DOM changes supports deleting lines |
| 33 | Chromium EditorView and reader | DOM changes can deal with large insertions |
| 42 | Chromium EditorView and reader | DOM changes properly handles selection for ambiguous backspace |
| 52 | Chromium EditorView and reader | DOM changes notices text changes at the end of a long document |
| 59 | Chromium EditorView and reader | DOM changes handles replacing a selection with a prefix of itself |
| 67 | Chromium EditorView and reader | DOM changes handles replacing a selection with a suffix of itself |
| 75 | Chromium EditorView and reader | DOM changes handles replacing a selection with a prefix of itself and something else |
| 83 | Chromium EditorView and reader | DOM changes handles replacing a selection with a suffix of itself and something else |
| 91 | Chromium EditorView and reader | DOM changes handles replacing a selection with new content that shares a prefix and a suffix |
| 99 | Chromium EditorView and reader | DOM changes handles appending |
| 107 | Chromium EditorView and reader | DOM changes handles deleting the first line and the newline after it |
| 114 | Chromium EditorView and reader | DOM changes handles deleting a line with an empty line after it |
| 121 | Chromium reader | DOM changes doesn't drop collapsed text |
| 133 | Chromium reader | DOM changes preserves text nodes when edited in the middle |
| 140 | Chromium reader | DOM changes preserves text nodes when edited at the start |
| 147 | Chromium reader | DOM changes preserves text nodes when edited at the end |
| 154 | Chromium reader | DOM changes doesn't insert newlines for block widgets |
| 169 | Chromium reader | DOM changes correctly handles changes ending on a widget |
| 187 | Chromium EditorView and reader | DOM changes calls input handlers |
| 197 | Chromium EditorView and reader | DOM changes ignores dom-changes in read-only mode |
| 205 | Chromium EditorView and reader | DOM changes can handle crlf insertion |
| 215 | Chromium EditorView and reader | DOM changes works when line breaks are multiple characters |
| 225 | Chromium reader | DOM changes doesn't insert a newline after a block widget |
| 237 | Chromium EditorView and reader | DOM changes can repair attributes on lines |
| 247 | Chromium EditorView and reader | DOM changes can repair attributes on marks |

## webtest-draw-decoration.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-draw-decoration.ts)
 · [`doc_view/test_draw_decoration.ml`](../test/upstream/view/doc_view/test_draw_decoration.ml)
 · [`viewport_state/upstream_cases.ml`](../test/upstream/view/viewport_state/upstream_cases.ml)

[`browser_editor_lifecycle.ml`](../test/melange/browser_editor_lifecycle.ml) exercises live browser selection points and CSS wrapper padding.

DOM identity cases run against the mounted EditorView in [the retained Chromium suite](../test/upstream/view/retained/browser/retained_browser.ml).

| Line | Status | Upstream title |
| ---: | --- | --- |
| 49 | Adapted | EditorView decoration renders tag names |
| 55 | Adapted | EditorView decoration renders attributes |
| 63 | Adapted | EditorView decoration updates for added decorations |
| 74 | Adapted | EditorView decoration updates for removed decorations |
| 82 | Adapted | EditorView decoration doesn't update DOM that doesn't need to change |
| 90 | Adapted | EditorView decoration nests decoration elements |
| 102 | Adapted | EditorView decoration drops entirely deleted decorations |
| 108 | Adapted | EditorView decoration doesn't merge separate decorations |
| 115 | Adapted | EditorView decoration merges joined decorations |
| 122 | Adapted | EditorView decoration properly joins decorations when partially reusing them |
| 135 | Adapted | EditorView decoration keeps identical but separate decorations separate |
| 142 | Adapted | EditorView decoration merges stacked decorations |
| 151 | Adapted | EditorView decoration keeps decorations together when deleting inside of them |
| 158 | Adapted | EditorView decoration does merge recreated decorations |
| 168 | Adapted | EditorView decoration breaks high-precedence ranges for low-precedence wrappers |
| 178 | Adapted | EditorView decoration draws outer decorations around others |
| 189 | Adapted | EditorView decoration properly updates the viewport gap when changes fall inside it |
| 202 | Adapted | EditorView decoration reuses mark nodes |
| 211 | Adapted | EditorView decoration doesn't get confused by marked sections that don't draw anything |
| 222 | Adapted | EditorView decoration properly handles random decorations and changes |
| 292 | Adapted | EditorView decoration widget draws widgets |
| 301 | Adapted | EditorView decoration widget supports editing around widgets |
| 308 | Adapted | EditorView decoration widget compares widgets with their eq method |
| 318 | Adapted | EditorView decoration widget notices replaced replacement decorations |
| 325 | Adapted | EditorView decoration widget allows replacements to shadow inner replacements |
| 333 | Adapted | EditorView decoration widget doesn't consider different widgets types equivalent |
| 343 | Adapted | EditorView decoration widget orders widgets by side |
| 354 | Chromium | EditorView decoration widget places the cursor based on side |
| 367 | Adapted | EditorView decoration widget preserves widgets alongside edits regardless of side |
| 376 | Adapted | EditorView decoration widget reuses widgets on empty lines |
| 383 | Adapted | EditorView decoration widget can update widgets in an empty document |
| 389 | Adapted | EditorView decoration widget doesn't duplicate widgets on line splitting |
| 395 | Adapted | EditorView decoration widget can remove widgets at the end of a line |
| 401 | Adapted | EditorView decoration widget can wrap widgets in marks |
| 419 | Adapted | EditorView decoration widget includes negative-side widgets in marks that end at their position |
| 425 | Adapted | EditorView decoration widget includes positive-side widgets in marks that start at their position |
| 431 | Adapted | EditorView decoration widget wraps widgets even when the mark starts at the same offset |
| 443 | Adapted | EditorView decoration widget merges text around a removed widget |
| 449 | Adapted | EditorView decoration widget draws buffers around widgets |
| 454 | Adapted | EditorView decoration widget doesn't draw unnecessary buffers between adjacent widgets |
| 460 | Adapted | EditorView decoration widget doesn't wrap buffers at the start of a mark in the mark |
| 465 | Adapted | EditorView decoration widget puts a buffer in front of widgets spanned by marks |
| 473 | Adapted | EditorView decoration widget reuses buffers on redraw |
| 481 | Adapted | EditorView decoration widget calls the destroy method on destroyed widgets |
| 494 | Adapted | EditorView decoration widget calls the destroy method widgets when the editor is destroyed |
| 504 | Adapted | EditorView decoration widget calls destroy on updated widgets |
| 517 | Adapted | EditorView decoration widget can show inline and block widgets next to each other after a position |
| 531 | Adapted | EditorView decoration widget can show inline and block widgets next to each other before a position |
| 545 | Adapted | EditorView decoration widget updates widgets when appropriate |
| 566 | Adapted | EditorView decoration replaced omits replaced content |
| 571 | Adapted | EditorView decoration replaced can replace across lines |
| 577 | Adapted | EditorView decoration replaced draws replacement widgets |
| 582 | Adapted | EditorView decoration replaced can handle multiple overlapping replaced ranges |
| 588 | Adapted | EditorView decoration replaced allows splitting a replaced range |
| 597 | Adapted | EditorView decoration replaced allows replacing a single replaced range with two adjacent ones |
| 607 | Adapted | EditorView decoration replaced can handle changes inside replaced content |
| 613 | Chromium | EditorView decoration replaced preserves selection endpoints inside replaced ranges |
| 627 | Adapted | EditorView decoration replaced draws buffers around replacements |
| 634 | Adapted | EditorView decoration replaced properly handles marks growing to include replaced ranges |
| 644 | Adapted | EditorView decoration replaced covers block ranges at the end of a replaced range |
| 652 | Adapted | EditorView decoration replaced raises errors for replacing decorations from plugins if they cross lines |
| 663 | Adapted | EditorView decoration replaced doesn't get confused by replaced ranges changing length |
| 687 | Adapted | EditorView decoration line attributes adds line attributes |
| 692 | Adapted | EditorView decoration line attributes updates when line attributes are added |
| 701 | Adapted | EditorView decoration line attributes updates when line attributes are removed |
| 709 | Adapted | EditorView decoration line attributes handles line joining properly |
| 715 | Adapted | EditorView decoration line attributes handles line splitting properly |
| 721 | Adapted | EditorView decoration line attributes can handle insertion |
| 756 | Adapted | EditorView decoration block widgets draws block widgets in the right place |
| 761 | Adapted | EditorView decoration block widgets adds widgets when they appear |
| 767 | Adapted | EditorView decoration block widgets removes widgets when they vanish |
| 774 | Adapted | EditorView decoration block widgets draws block ranges |
| 779 | Adapted | EditorView decoration block widgets can add widgets at the end and start of the doc |
| 785 | Adapted | EditorView decoration block widgets can add widgets around inner lines |
| 791 | Adapted | EditorView decoration block widgets can replace an empty line with a range |
| 796 | Adapted | EditorView decoration block widgets can put a block range in the middle of a line |
| 805 | Adapted | EditorView decoration block widgets can draw a block range that partially overlaps with a collapsed range |
| 812 | Chromium | EditorView decoration block widgets doesn't redraw unchanged widgets |
| 825 | Chromium | EditorView decoration block widgets does redraw changed widgets |
| 834 | Adapted | EditorView decoration block widgets allows splitting a block widget |
| 843 | Adapted | EditorView decoration block widgets block replacements cover inline widgets but not block widgets on their sides |
| 853 | Adapted | EditorView decoration block widgets block replacements cover inline replacements at their sides |
| 862 | Adapted | EditorView decoration block widgets doesn't draw replaced lines even when decorated |
| 870 | Adapted | EditorView decoration block widgets draws lines around non-inclusive block widgets |
| 879 | Adapted | EditorView decoration block widgets raises an error when providing block widgets from plugins |
| 917 | Adapted | EditorView decoration block wrappers can wrap a line |
| 922 | Adapted | EditorView decoration block wrappers can wrap multiple lines |
| 927 | Adapted | EditorView decoration block wrappers only takes effect at the start of a line |
| 932 | Adapted | EditorView decoration block wrappers can nest wrappers |
| 939 | Adapted | EditorView decoration block wrappers uses precedence to determine nesting order |
| 947 | Adapted | EditorView decoration block wrappers uses rank to determine nesting order within a source |
| 956 | Adapted | EditorView decoration block wrappers doesn't join individual wrappers |
| 961 | Adapted | EditorView decoration block wrappers can handle changes in wrappers |
| 967 | Adapted | EditorView decoration block wrappers can handle replacements at end of wrappers |
| 973 | Adapted | EditorView decoration block wrappers can skip large distances correctly |
| 981 | Chromium | EditorView decoration block wrappers represents wrapper padding and borders as ghost widgets |
| 1003 | Chromium | EditorView decoration block wrappers properly measures nested wrapper padding |

## webtest-draw.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-draw.ts)
 · [`doc_view/test_draw.ml`](../test/upstream/view/doc_view/test_draw.ml)
 · [`viewport_state/upstream_cases.ml`](../test/upstream/view/viewport_state/upstream_cases.ml)
 · [`surfaces/upstream_scroll_cases.ml`](../test/upstream/view/surfaces/upstream_scroll_cases.ml)
 · [`editor_core/editor_core_cases.ml`](../test/upstream/view/editor_core/editor_core_cases.ml)

[`browser_editor_lifecycle.ml`](../test/melange/browser_editor_lifecycle.ml) drives late DOM attachment, shadow-root themes, asynchronous widget growth, range scrolling, selection render windows, scroll anchoring, and viewport gaps for hidden text. The widget-height adaptation also runs in the deterministic viewport suite.

DOM identity cases run against the mounted EditorView in [the retained Chromium suite](../test/upstream/view/retained/browser/retained_browser.ml).

| Line | Status | Upstream title |
| ---: | --- | --- |
| 35 | Adapted | EditorView drawing follows updates to the document |
| 46 | Adapted | EditorView drawing works in multiple lines |
| 62 | Adapted | EditorView drawing can split a line |
| 68 | Chromium | EditorView drawing redraws lazily |
| 80 | Adapted | EditorView drawing notices the doc needs to be redrawn when only inserting empty lines |
| 86 | Adapted | EditorView drawing draws BR nodes on empty lines |
| 95 | Chromium | EditorView drawing only draws visible content |
| 110 | Chromium | EditorView drawing scrolls the selection into view when asked |
| 120 | Chromium | EditorView drawing can scroll ranges into view |
| 142 | Chromium | EditorView drawing keeps a drawn area around selection ends |
| 152 | Adapted | EditorView drawing can handle replace-all like events |
| 164 | Adapted | EditorView drawing can replace across line boundaries |
| 170 | Adapted | EditorView drawing can handle deleting a line's content |
| 176 | Adapted | EditorView drawing can insert blank lines at the end of the document |
| 182 | Adapted | EditorView drawing can handle deleting the end of a line |
| 189 | Adapted | EditorView drawing correctly handles very complicated transactions |
| 218 | Chromium | EditorView drawing notices it is added to the DOM even if initially detached |
| 229 | Chromium | EditorView drawing hides parts of long lines that are horizontally out of view |
| 245 | Chromium | EditorView drawing stabilizes the scroll position in the middle |
| 253 | Chromium | EditorView drawing stabilizes the scroll position at the end |
| 261 | Chromium | EditorView drawing doesn't overcompensate scroll position for poorly estimated height |
| 287 | Chromium | EditorView drawing hides parts of long lines that are vertically out of view |
| 308 | Chromium | EditorView drawing properly attaches styles in shadow roots |
| 320 | Adapted | EditorView drawing allows editor attributes to override each other |
| 329 | Chromium | EditorView drawing updates height info when a widget changes size |
| 347 | Adapted | EditorView drawing reuses line nodes |
| 359 | Adapted | EditorView drawing splits long stretches of text into chunks |

## webtest-events.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-events.ts)
 · [`editor_core/editor_core_cases.ml`](../test/upstream/view/editor_core/editor_core_cases.ml)

All seven cases execute with a
[fake host](../test/upstream/view/editor_core/editor_core_cases.ml) and with
[Chromium DOM event dispatch](../test/melange/browser_editor_input.ml).

| Line | Status | Upstream title |
| ---: | --- | --- |
| 19 | Chromium EditorView and fake host | EditorView events runs built-in handlers |
| 25 | Chromium EditorView and fake host | EditorView events runs custom handlers |
| 32 | Chromium EditorView and fake host | EditorView events runs handlers in the right order |
| 43 | Chromium EditorView and fake host | EditorView events stops running handlers on handled events |
| 53 | Chromium EditorView and fake host | EditorView events runs observers before handlers |
| 63 | Chromium EditorView and fake host | EditorView events can dynamically change event handlers |
| 80 | Chromium EditorView and fake host | EditorView events runs handlers with this bound to the plugin |

## webtest-extension.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-extension.ts)
 · [`editor_core/editor_core_cases.ml`](../test/upstream/view/editor_core/editor_core_cases.ml)
 · [`viewport_state/upstream_cases.ml`](../test/upstream/view/viewport_state/upstream_cases.ml)

| Line | Status | Upstream title |
| ---: | --- | --- |
| 7 | Adapted | EditorView extension calls update when the viewport changes |
| 33 | Adapted | EditorView extension calls update on plugins |
| 54 | Adapted | EditorView extension allows content attributes to be changed through effects |
| 59 | Adapted | EditorView extension allows editor attributes to be changed through effects |
| 65 | Adapted | EditorView extension redraws the view when phrases change |
| 83 | Adapted | EditorView extension supports plugins with arguments |

## webtest-hover.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-hover.ts)

[The four shared hover cases](../test/upstream/view/tooltip/tooltip_cases.ml) run through native retained and Melange Node deterministic hosts and a mounted Chromium editor. Their registry entries list all three targets.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 57 | Chromium | hoverTooltip renders one tooltip view in container |
| 64 | Chromium | hoverTooltip renders two tooltip views in container |
| 72 | Chromium | hoverTooltip adds tooltip view if mouse moves into the range |
| 85 | Chromium | hoverTooltip removes tooltip view if mouse moves outside of the range |

## webtest-motion.ts

[Pinned source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-motion.ts)

[`browser_editor_lifecycle.ml`](../test/melange/browser_editor_lifecycle.ml) reads and writes live DOM selections through the retained host.

| Line | Status | Upstream title |
| ---: | --- | --- |
| 33 | Chromium | EditorView selection can read the DOM selection |
| 56 | Chromium | EditorView selection syncs the DOM selection with the editor selection |
