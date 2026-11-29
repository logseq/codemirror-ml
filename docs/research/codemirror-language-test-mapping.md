# CodeMirror language test mapping

Use the [parity matrix][matrix] for release pins and the [oracle ledger][ledger]
for the captured upstream results. The 13 direct cases below match the ledger's
`language` rows by source file, registration line and full title at Language
6.13.1. The [upstream test report][report] describes the reference runner, and
the [Language and Lezer inventory][inventory] describes the APIs. This document
proposes OCaml test placement and fixtures. It records no OCaml implementation
or test results for these contracts.

## Direct cases and minimum dependencies

**Common** means Lezer's parser, tree and fragment interfaces. **LR** adds the
Lezer LR runtime and JavaScript grammar. **State** means real editor text,
facets, effects or transactions as named in the row. **View data** means ranges
and decorations usable without creating an `EditorView`. All 13 upstream cases
run in Node. Viewport cases can supply the range through the parse context.

| Upstream case | Minimum dependencies for the direct port | Fixture and assertions to retain |
| --- | --- | --- |
| [Fold L15][f15] · Folding stores fold state | State + View data | Apply two fold effects to the eight-line document, then unfold the second range. Assert `0-3 4-7` and then `0-3` from the field's decoration ranges. |
| [Fold L26][f26] · Folding can store fold state as JSON | State + View data | Fold `[4,7)` and `[8,11)`, round-trip with the `fold` field registered in both `EditorState` conversions, and assert `4-7 8-11` after restoration. |
| [Stream L33][s33] · StreamLanguage can parse content | Stream language + Common | Parse `if (x) return 500` directly and compare the full ordered tree `Document(keyword,punctuation,variableName,punctuation,keyword,number)`. |
| [Stream L38][s38] · StreamLanguage can reuse state on updates | Stream language + Common fragments + State | Install the callback-counting mode over 100 repetitions of the source text. Reset the `startState` counter, delete `[5000,5001)` through a transaction, and assert zero fresh initializations. |
| [Stream L49][s49] · StreamLanguage can find the correct parse state for indentation | Stream language + Common + State | Use 200 lines of `"abcdefg"` and the token-counting mode. Query `getIndentation` at 0, 10, 100 and 1000 and assert 0, 1, 10 and 100 respectively. |
| [Stream L67][s67] · StreamLanguage will make up a state when the viewport is far away from the frontier | Stream language + Common fragments + State and viewport input | Set `[4000,8000)`, insert 10,000 repeated lines at 3000, and resolve with right bias. Assert `Document` at 10000, `number` at 805000, and 2000 < visited node count < 4000. Reset the viewport and insert `?` at 100000, then assert `number` at 5000 and `Document` at 50000. |
| [Stream L88][s88] · StreamLanguage doesn't parse beyond the viewport | Stream language + Common fragments + State and viewport input | Set `[0,4000)` and insert 100 repeated lines at 5000. Resolve with right bias and assert `number` at 2000 and `Document` at 6000. |
| [Stream L104][s104] · StreamLanguage supports gaps | Stream language + Common ranged parsing | Keep all five disjoint input ranges from the source. Assert the six-`number` tree and right-biased resolutions at 17, 20, 26 and 32 with exact node ranges `[17,19)`, `[20,22)`, `[26,28)` and `[32,37)`. |
| [Stream L115][s115] · StreamLanguage accepts custom token types | Stream language + Common + Highlight tag | Map `foo` to a fresh tag and assert that parsing `hello` yields `Document(foo)`. The direct assertion is the node name. |
| [Syntax L19][p19] · ParseContext can parse a document | Common + LR + State | Create a full-document parse context for `let x = 10`, run `work(1e8)`, and assert `Script(VariableDeclaration(let,VariableDefinition,Equals,Number))`. |
| [Syntax L25][p25] · ParseContext can parse incrementally | Common fragments + LR + State + clock | On the 5,000-line fixture, preserve the early return if `work(10)` finishes and the `<25 ms` bound otherwise. On the latter path, assert completion via `work(1e8)` and original tree length, then replace `[0,5)` with `let` and assert `work(50)` completes, new tree length and prefix `Script(VariableDeclaration(let,`. |
| [Syntax L44][p44] · Indentation tracks indent units | State facet + isolated indentation functions | Check width and emitted whitespace for default spaces `(2, four spaces for 4 columns)`, three spaces `(3, four spaces for 4)`, tabs with size 8 `(8, two tabs for 16)`, and U+3000 `(1, two U+3000 characters for 2)`. |
| [Syntax L59][p59] · Indentation errors for bad indent units | State facet + isolated unit validation | Create states with `""`, `"\t "` and `"hello"` and require the `Invalid indent unit` failure for each. Keep the state-construction assertion alongside direct validator tests. |

Use the upstream source literals for direct fixtures and carry the ledger
identity into each result. For the incremental parse case, record when the
upstream fast-machine branch bypasses the timed assertions. Add a separate
scripted partial parser and controllable clock for deterministic pause, resume
and fragment remapping; keep the JavaScript-grammar case on a controlled runner.

## Fixtures for contracts outside those assertions

Run isolated fixtures through the same shared API on native and Melange.
Capture new expected outputs from the pinned JavaScript reference. Record
UTF-16 offsets for ranges and text positions, and columns for indentation.
The following fixtures have their own identities outside the 13 ledger rows.

| Contract | Isolated fixture and observable | Integration required for the remaining claim |
| --- | --- | --- |
| `StringStream` | Replay a line containing a tab, U+3000, an astral character and a regex capture. Record each operation's return value, UTF-16 `pos` and `start`, `current`, tab-aware `column`, explicit indentation override (including `0`), and EOF. Include unsuccessful and non-consuming matches. Use the [Streamparser release source][stream]. | Editor-independent. The StreamLanguage rows separately cover parsing, checkpoints and viewport behavior. |
| Language description and metadata | Use fake loader completions to assert one invocation for concurrent `load` calls, cached success and retry after rejection. Use names, short aliases, suffix and filename regex with conflicting matches to assert ordering. | Common + State for active language and data lookup. Mount a language at a nonzero offset with disjoint ranges and two same-named facet identities. Query both sides of range endpoints and assert ordered data for `extend` and `replace`, plus active-language identity and reported regions. |
| Highlight selectors and overlays | Build a host node at `[2,12)` with host-relative overlay ranges `[1,3)` and `[6,8)`. Give the host an inherited selector and the inner top a scoped highlighter, then repeat with an opaque selector. Compare the ordered `(from, to, classes)` across both overlays and the gap, and clip at `[4,9)`. Add a replacement mount and a `highlightCode` text/break trace. [Lezer Highlight source][highlight] | Lezer Common + Highlight for the tree and spans. State + the view decoration update contract for replaying a temporarily shorter tree, change mapping and disjoint visible ranges and comparing emitted decoration ranges. |
| Highlight style selection and theme | Define styles with repeated fixed classes and two tags whose generated rules target the same CSS property. Record class and declaration order, normalizing generated class IDs consistently across rules and spans. | Use State with the dark-theme facet to query `highlightingFor` under light and dark themes, both with and without a top scope. Assert duplicate classes, first fallback when the enabled main list is empty, suppression of fallbacks when an enabled main yields no class, and fallback selection ahead of theme gating. An installed view is required for CSS mounting and computed cascade in a browser, or the equivalent resolved style in the native adapter. [Language Highlight source][cm-highlight] |
| Fold range discovery | Feed ordered fold service callbacks a line range, logging calls and the first returned range. Use a Common tree with nested `foldNodeProp` candidates, an error-ended node and a partial frontier; check right-biased line-end lookup, outer candidate selection, `foldInside` endpoints and the strict 50-unit frontier cutoff. | State for facet ordering and document length versus parsed length. Common for the actual biased tree stack and node properties. No installed view is needed. [Fold source][fold] |
| Fold effects and presentation | Replay mapped fold/unfold effects across insertions at each endpoint and a deletion that collapses a range. Capture sorted ranges and JSON, including rejection of an odd-length array. | State + View data for delete-event versus programmatic changes, explicit selection at fold boundaries, effect batches and placeholder data preparation. An installed view is needed for gutter clicks, placeholder rendering, line-block commands and announcements. [Fold source][fold] |
| Indent services and syntax strategies | Test homogeneous unit validation and formatting, including a tab remainder. Script service results as defer, inherit or a column count (including zero) and assert decision and call order. Use a Common tree with a mounted unclosed construct and simulated breaks to distinguish delimiter alignment, incomplete-tree coverage and an explicit `null` strategy. | State for service precedence, document lines and sequential `indentRange` overrides. Common for real mixed-tree resolution and syntax fallback. Drive `indentOnInput` through State transactions with matching and nonmatching user events, checking exact edits and multi-selection results. [Indent source][indent] |

[matrix]: ../parity-matrix.md
[ledger]: ../../test/oracle/codemirror-upstream-case-ledger.csv
[report]: codemirror-upstream-tests-report.md
[inventory]: codemirror-language-lezer-inventory.md
[f15]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-fold.ts#L15
[f26]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-fold.ts#L26
[s33]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L33
[s38]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L38
[s49]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L49
[s67]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L67
[s88]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L88
[s104]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L104
[s115]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts#L115
[p19]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts#L19
[p25]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts#L25
[p44]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts#L44
[p59]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts#L59
[stream]: https://code.haverbeke.berlin/codemirror/streamparser/src/commit/9419d08a7c8559151f73545425e1953fb1d2e0f8/src/stringstream.ts
[highlight]: https://code.haverbeke.berlin/lezer/highlight/src/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5/src/highlight.ts
[cm-highlight]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/highlight.ts
[fold]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/fold.ts
[indent]: https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/indent.ts
