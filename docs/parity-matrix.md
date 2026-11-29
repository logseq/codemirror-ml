# Upstream parity matrix

The [specification](specification.md#3-upstream-baseline) lists 37 CodeMirror
repositories. The table records their full release commits as resolved on
2026-11-29. Use these commits when porting behavior and tests. See
[upstream research](research/) for package inventories and parser and utility
dependencies.

The [release manifest](../test/oracle/codemirror-upstream-manifest.json)
lists tracked suite sources, support files, fixture hashes, and individual
registrations from the pinned releases. The
[oracle tooling](../tooling/oracle/README.md) explains how to regenerate the table
and how the release inventory reconciles with the historical research capture.
The release rows report upstream discovery. OCaml conformance evidence is
tracked separately below.

<!-- BEGIN GENERATED UPSTREAM RELEASE INVENTORY -->

| Upstream repository | Release | Commit | Node files / cases | Browser files / cases | Support / fixture files |
| --- | --- | --- | ---: | ---: | ---: |
| `state` | `6.7.6` | [`651084c8a322b3a19b2bb3e00eee7d4a61d641af`](https://code.haverbeke.berlin/codemirror/state/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af) | 7 / 172 | 0 / 0 | 0 / 0 |
| `view` | `6.44.2` | [`139478818ccfd18b2625d3b6a7e5449087065225`](https://code.haverbeke.berlin/codemirror/view/commit/139478818ccfd18b2625d3b6a7e5449087065225) | 1 / 24 | 11 / 369 | 1 / 0 |
| `language` | `6.13.1` | [`21a38068286652eceb17d8e02da88cbed52f8263`](https://code.haverbeke.berlin/codemirror/language/commit/21a38068286652eceb17d8e02da88cbed52f8263) | 3 / 13 | 0 / 0 | 0 / 0 |
| `streamparser` | `6.0.0` | [`9419d08a7c8559151f73545425e1953fb1d2e0f8`](https://code.haverbeke.berlin/codemirror/streamparser/commit/9419d08a7c8559151f73545425e1953fb1d2e0f8) | 0 / 0 | 0 / 0 | 0 / 0 |
| `commands` | `6.11.2` | [`2d2511920a7201ba65e3a9d86e5bd941aef8dc25`](https://code.haverbeke.berlin/codemirror/commands/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25) | 3 / 143 | 1 / 57 | 1 / 0 |
| `search` | `6.7.3` | [`d1153bef3f36e9576108f928f0bc3251ff7ba4c9`](https://code.haverbeke.berlin/codemirror/search/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9) | 3 / 49 | 0 / 0 | 0 / 0 |
| `autocomplete` | `6.20.4` | [`5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc`](https://code.haverbeke.berlin/codemirror/autocomplete/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc) | 0 / 0 | 1 / 1 | 0 / 0 |
| `lint` | `6.9.8` | [`f71583124fa13052d0ac1c5ead5813448a429353`](https://code.haverbeke.berlin/codemirror/lint/commit/f71583124fa13052d0ac1c5ead5813448a429353) | 1 / 7 | 0 / 0 | 0 / 0 |
| `collab` | `6.1.1` | [`b793fbc1992bdcad24e7c366b12b4c1e8d245327`](https://code.haverbeke.berlin/codemirror/collab/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327) | 2 / 24 | 0 / 0 | 0 / 0 |
| `language-data` | `6.5.2` | [`e0a0578fc1d1d678bec348fd409d0100a834be34`](https://code.haverbeke.berlin/codemirror/language-data/commit/e0a0578fc1d1d678bec348fd409d0100a834be34) | 0 / 0 | 0 / 0 | 0 / 0 |
| `merge` | `6.13.0` | [`d206cc871bf9f8bdaaa46e1030265da8bce468b5`](https://code.haverbeke.berlin/codemirror/merge/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5) | 2 / 31 | 0 / 0 | 0 / 0 |
| `lsp-client` | `6.3.1` | [`dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed`](https://code.haverbeke.berlin/codemirror/lsp-client/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed) | 0 / 0 | 1 / 27 | 1 / 0 |
| `basic-setup` (`codemirror` package) | `6.0.2` | [`76462c05acb10fe77e0f04edd7fcddfeb9987abd`](https://code.haverbeke.berlin/codemirror/basic-setup/commit/76462c05acb10fe77e0f04edd7fcddfeb9987abd) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-javascript` | `6.2.5` | [`a202a000e8d3d107d1c340db933d9f09a828308a`](https://code.haverbeke.berlin/codemirror/lang-javascript/commit/a202a000e8d3d107d1c340db933d9f09a828308a) | 2 / 22 | 0 / 0 | 0 / 0 |
| `lang-java` | `6.0.2` | [`a75c10204fccf9b42d1172208a5eb7799a54c11e`](https://code.haverbeke.berlin/codemirror/lang-java/commit/a75c10204fccf9b42d1172208a5eb7799a54c11e) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-json` | `6.0.2` | [`ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85`](https://code.haverbeke.berlin/codemirror/lang-json/commit/ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-cpp` | `6.0.3` | [`6abf50cbc667c1fcebbf37d6d70c8e159eb41090`](https://code.haverbeke.berlin/codemirror/lang-cpp/commit/6abf50cbc667c1fcebbf37d6d70c8e159eb41090) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-php` | `6.0.2` | [`ce25655e29f32714d3f9b7b3732084445821907d`](https://code.haverbeke.berlin/codemirror/lang-php/commit/ce25655e29f32714d3f9b7b3732084445821907d) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-python` | `6.2.1` | [`b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47`](https://code.haverbeke.berlin/codemirror/lang-python/commit/b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47) | 1 / 16 | 0 / 0 | 0 / 0 |
| `lang-go` | `6.0.1` | [`b6aa0b765989c9bc0924def77fdef2f25be5ca70`](https://code.haverbeke.berlin/codemirror/lang-go/commit/b6aa0b765989c9bc0924def77fdef2f25be5ca70) | 1 / 13 | 0 / 0 | 0 / 0 |
| `lang-css` | `6.3.1` | [`253b0baa868d87d0a57fd9e1ac5415b20881ccaf`](https://code.haverbeke.berlin/codemirror/lang-css/commit/253b0baa868d87d0a57fd9e1ac5415b20881ccaf) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-sass` | `6.0.2` | [`ecf8367100b898a2ee8b0ba9fdeda787d0acced6`](https://code.haverbeke.berlin/codemirror/lang-sass/commit/ecf8367100b898a2ee8b0ba9fdeda787d0acced6) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-html` | `6.4.12` | [`de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036`](https://code.haverbeke.berlin/codemirror/lang-html/commit/de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036) | 1 / 17 | 0 / 0 | 0 / 0 |
| `lang-sql` | `6.10.0` | [`62abf00f18da6146b8de63f654a48b0faabd9f7a`](https://code.haverbeke.berlin/codemirror/lang-sql/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a) | 2 / 56 | 0 / 0 | 0 / 0 |
| `lang-rust` | `6.0.2` | [`b78f62a7f3457c876f823460dc1123130a96ffa0`](https://code.haverbeke.berlin/codemirror/lang-rust/commit/b78f62a7f3457c876f823460dc1123130a96ffa0) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-xml` | `6.1.0` | [`6fb53b56f59167def8d13f6838113c7f09c70984`](https://code.haverbeke.berlin/codemirror/lang-xml/commit/6fb53b56f59167def8d13f6838113c7f09c70984) | 1 / 17 | 0 / 0 | 0 / 0 |
| `lang-markdown` | `6.5.3` | [`7c1d1986d689b603d4e65e2b578a008321e764b4`](https://code.haverbeke.berlin/codemirror/lang-markdown/commit/7c1d1986d689b603d4e65e2b578a008321e764b4) | 1 / 57 | 0 / 0 | 0 / 0 |
| `lang-lezer` | `6.0.2` | [`b963aba946a100f1210ded02f4b39bef40019c12`](https://code.haverbeke.berlin/codemirror/lang-lezer/commit/b963aba946a100f1210ded02f4b39bef40019c12) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-wast` | `6.0.2` | [`3739cffcc59c4c0a443ef78329a2b281fe71ab7c`](https://code.haverbeke.berlin/codemirror/lang-wast/commit/3739cffcc59c4c0a443ef78329a2b281fe71ab7c) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-angular` | `0.1.4` | [`55bf1cdebf806484d223c694f8b84584a54d5794`](https://code.haverbeke.berlin/codemirror/lang-angular/commit/55bf1cdebf806484d223c694f8b84584a54d5794) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-vue` | `0.1.3` | [`50efb40d5a538b9397953b4eb51d94d984ab9efa`](https://code.haverbeke.berlin/codemirror/lang-vue/commit/50efb40d5a538b9397953b4eb51d94d984ab9efa) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-liquid` | `6.3.4` | [`2afa0e21101505fdf5f433c14c5f757f90115179`](https://code.haverbeke.berlin/codemirror/lang-liquid/commit/2afa0e21101505fdf5f433c14c5f757f90115179) | 1 / 26 | 0 / 0 | 0 / 0 |
| `lang-less` | `6.0.2` | [`a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c`](https://code.haverbeke.berlin/codemirror/lang-less/commit/a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c) | 1 / 21 | 0 / 0 | 0 / 0 |
| `lang-yaml` | `6.1.3` | [`1a5b4f7d1e5692181aa55c2dbad94da07b8ed944`](https://code.haverbeke.berlin/codemirror/lang-yaml/commit/1a5b4f7d1e5692181aa55c2dbad94da07b8ed944) | 0 / 0 | 0 / 0 | 0 / 0 |
| `lang-jinja` | `6.0.1` | [`e317d9b9da2ab0e04ad8f181348870ca44c18e1c`](https://code.haverbeke.berlin/codemirror/lang-jinja/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c) | 2 / 37 | 0 / 0 | 0 / 1 |
| `legacy-modes` | `6.5.5` | [`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`](https://code.haverbeke.berlin/codemirror/legacy-modes/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7) | 0 / 0 | 0 / 0 | 0 / 0 |
| `theme-one-dark` | `6.1.3` | [`5c4c69e48964fab6b3fbb2b60501533ff69d5238`](https://code.haverbeke.berlin/codemirror/theme-one-dark/commit/5c4c69e48964fab6b3fbb2b60501533ff69d5238) | 0 / 0 | 0 / 0 | 0 / 0 |
| **Total** | | | **35 / 745** | **14 / 454** | **3 / 1** |

<!-- END GENERATED UPSTREAM RELEASE INVENTORY -->

## Port coverage

The scaffold contains native and Melange smoke tests. Coverage for the
runtime regexp primitive, streamparser, language, Unicode, autocomplete and
lint slices is recorded below.

For each port, record the upstream tests and their corresponding OCaml tests,
with the verification status on both platforms. Record the upstream package
and TypeScript module paths alongside their OCaml counterparts, with the
reason for any module merge or split. Record any approved omission
with the upstream test file and name, the reason, the equivalent invariant
covered, and the approval reference.


## JavaScript runtime primitive

| Upstream boundary | OCaml module | Scope |
| --- | --- | --- |
| ECMAScript `RegExp`, used by `search/src/regexp.ts`, language modules and legacy modes | [`Codemirror_regexp`](../src/regex/README.md) | A shared typed interface for the JavaScript runtime primitive, with separate native and Melange engines. The search cursor in `search/src/regexp.ts` and the search query and replacement policy in `search/src/search.ts` retain their own upstream module boundaries. |

The [differential regexp tests](../test/regexp/README.md) cover the runtime
primitive with 116 cases and 599 checks per backend. Melange matches Node 24.21.0
on all checks. Native matches 593 checks and verifies exact alternate results
for six checks across two cases. The CodeMirror package counts above track
direct upstream tests.

### Streamparser and language slices

Native and Melange each pass eight supplemental Streamparser cases, five
supplemental Language cases, and isolated portions of two upstream Language
cases. Full upstream Language coverage remains at 0 of 13 cases.

| Upstream source | OCaml correspondence | Native | Melange (Node) |
| --- | --- | --- | --- |
| `streamparser/src/stringstream.ts` | `codemirror-ml.streamparser` → `String_stream`. Its `Text` aliases the shared lossless `Utf16` type. Column counting stays here because the upstream stream counts UTF-16 units, including paired surrogates. | 8 supplemental cases pass | 8 supplemental cases pass |
| `streamparser/src/index.ts` | The Dune package wrapper re-exports `String_stream` and `Stream_parser`. The latter holds the typed callback configuration extracted from the TypeScript entry point. | Built | Built |
| `language/src/stream-parser.ts` | `codemirror-ml.language` → `Stream_parser` for the progress guard and `String_stream` re-export. | 1 supplemental case passes | 1 supplemental case passes |
| `language/src/indent.ts` | `codemirror-ml.language` → `Indent` for priority-ordered unit validation, width and rendering. | 2 isolated case portions pass | 2 isolated case portions pass |
| `language/src/language.ts` | `codemirror-ml.language` → `Language.Description` for language matching and load caching, and `Language.Data` for typed metadata contributions and base precedence. | 4 supplemental cases pass | 4 supplemental cases pass |

The indentation tests carry the assertions from `test/test-syntax.ts` L44
(“tracks indent units”) and L59 (“errors for bad indent units”). Their
`EditorState` construction and facet wiring remain pending. See the
[language case map](research/codemirror-language-test-mapping.md) for all 13
full cases and the tree, transaction and view requirements for each.
An additional local differential with the upstream `EditorState` verified
332 indentation configurations and 10,336 rendered strings.

`String_stream` takes positive integer tab sizes. Its regex and Unicode
lowercase matcher callbacks require the corresponding host behavior for upstream
parity. A local differential run against Streamparser 6.0.0 on Node covered
65,536 BMP code units for indentation and whitespace and 32,000 seeded stream
operations, with Node's regex and Unicode lowercase used as callback providers.
Another 32,000 seeded checks verified the linear substring search and
indentation cache on mutated lines against the same release.
The typed tokenizer configuration requires start and copy callbacks to specify
the OCaml state representation. The future Language driver will consume its
metadata and token-merging flag when building Lezer trees.

`Language.Description` takes typed adapters for ECMAScript UTF-16 text
operations and serialized async execution. The native and Melange tests use
controllable async completions and verify first-match order, shared in-flight
loads, cached success and retry after failure. `Language.Data` currently
operates on already ordered contributions. EditorState facets and Lezer
mounted-language queries will supply the contributions by position.

Run `dune build --force @streamparser-perf` to measure repeated-prefix substring
search, repeated indentation queries and token slicing with advancing columns
at 8,192 and 32,768 code units. The benchmark checks elapsed-time and allocation
scaling. It reports OCaml allocated bytes and Node/V8 sampled allocated bytes
separately. Token slices are constant-time views of the existing immutable line.
Token columns advance incrementally with start offsets. Line indentation is
computed once per assigned line. Extra substring search space is bounded by
the pattern length and single-unit searches use constant extra space.

### Unicode primitives

| Upstream | Released behavior covered | Native | Melange (Node) |
| --- | --- | --- | --- |
| `@marijn/find-cluster-break` `1.0.4` ([`098961685c964055851434a40cbffb815057cc06`](https://code.haverbeke.berlin/marijn/find-cluster-break/commit/098961685c964055851434a40cbffb815057cc06)) | `test/test-cluster.js` → `test/unicode/test_unicode.ml`, 5/5 cases. Additional cases cover backward and interior offsets, optional extenders, isolated surrogates and table boundaries. | Pass | Pass |
| `@codemirror/state` `6.7.6` | `src/char.ts` code-point helpers and `src/column.ts`. The release has no direct tests for these helpers. Supplemental cases cover surrogate halves and pairing, whole clusters, tab overshoot, strict misses and the difference in tab advancement between counting and finding. | Pass | Pass |

The portable UTF-16 API uses `None` for an absent code point or a strict
column miss (upstream `NaN` and `-1`, respectively). Columns take positive
integer tab sizes and integer coordinates. UTF-8 conversion reports malformed
data and preserves arbitrary UTF-16 via the separate code-unit codec.

### Autocomplete core

`codemirror-ml.autocomplete` mirrors the upstream source modules. The core
logic remains in the same source modules as upstream. Extensions, effects
and View code will be wired to those modules during editor integration.

| Upstream source | OCaml module | Core coverage and remaining integration |
| --- | --- | --- |
| `completion.ts` | `Codemirror_ml_autocomplete.Completion` | Completion, context and result types, static-list source, commit-character precedence, insertion plan. Syntax-tree source gates, general regex context helpers, source identity caching and transaction effects require editor integration. |
| `filter.ts` | `Codemirror_ml_autocomplete.Filter` | Strict and fuzzy matching, scores and UTF-16 highlight spans. |
| `state.ts` | `Codemirror_ml_autocomplete.State` | Per-source range and result updates, ranking, section order, deduplication and application dispatch. Completion field publication, dialog state and extension wiring remain. |
| `snippet.ts` | `Codemirror_ml_autocomplete.Snippet` | Parsing, insertion, linked selection, field navigation, pointer hit testing and tracked range mapping. The host installs extensions and renders fields. |
| `config.ts`, `view.ts`, `tooltip.ts`, `theme.ts`, `word.ts`, `closebrackets.ts`, `index.ts` | Pending | Facets, completion commands and scheduling, UI, word completion, bracket closing and package exports. |

The 38 upstream scenarios run inside a single Mocha case. The shared OCaml
fixtures in `test/upstream/autocomplete/test_completion.ml` adapt 31 bodies
covering ranking, source and result updates, static lists and application.
`test/upstream/autocomplete/test_snippet.ml` adapts the upstream snippet
case for selecting the first field and using `${0}` as the final stop. The
native and Melange runners use the same fixtures. [Pinned upstream test](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts)

Supplemental coverage includes eight completion fixtures and eleven snippet
fixtures. `test_completion_match.ml` adds 32 matcher fixture groups with
88 candidate checks. Eight of those groups isolate matcher behavior from
scenarios already counted above. The remaining 24 cover strict matching,
case folding, score boundaries, UTF-16 spans and matcher reuse.

| Pending upstream scenario | Required integration |
| --- | --- |
| will eagerly populate the result list when a source is slow | Independently publish completed and pending query results in the view plugin. |
| resets selection after refinement | Reconcile the current dialog selection and assert rendered ARIA selection. |
| adjust completions when changes happen during query | Schedule and publish a slow query across transactions. The core fixture checks typing replay and reranking of a mapped result. |
| doesn't cancel completions when deleting before they finish | Keep a pending query across Backspace and requery when needed. The core fixture checks that replay requests a fresh span-less result. |
| preserves the dialog on irrelevant changes | Preserve tooltip DOM identity across an unrelated transaction. |
| calls abort handlers | Deliver abort callbacks and expose the aborted flag from the scheduler. |

Shared adapter contracts use UTF-16 code units, including isolated
surrogates. The host provides ECMAScript full-string case conversion for
matching and a locale comparator over completion sort labels. It also
supplies transaction classification, biased position mapping and range
composition, line-separator normalization, picked annotations, and snippet
selection normalization. Completion matching and snippet editing can use
these same contracts in a native view or a browser view.

The completion reducer preserves ready-state identity when an unrelated
edit leaves the range and mapped result unchanged. The `needs_rerank`
predicate mirrors upstream invalidation using result identity, range
touches, selection and publication. Ranking uses linear temporary storage
for stable sorting and compaction. Ordered section indices bound lookup
cost even when names share long prefixes. Multi-range application shares
the converted payload and reads the main prefix at most once. Literal
matching uses a linear substring search and the upstream approximate scan
limit. Snippet mapping shares unchanged ranges, and checks explicit
multiple selections with a sorted containment sweep. Single-line snippets
need no document indentation read. The parser resumes blocked outer
placeholders at the inner rewrite seam to avoid rescanning long prefixes.
For backwards rewrites, it groups starts and shifts suffix groups lazily.
Captured names still take work proportional to their total captured
length, which can grow quadratically for progressively longer nested
names.

Run the measurement workloads with
`dune exec test/perf/autocomplete/native_runner.exe`,
`dune build @autocomplete-melange-perf` and
`dune build @autocomplete-melange-allocation`. Native reports GC allocation
per operation. Melange/Node reports throughput and an optional V8 allocation
sample over the entire run. The shared multi-cursor workload requires 256
prefix slices and one converted 1,024-unit payload for 256 edits on a
virtual ten-million-unit document.

On arm64 macOS with OCaml 5.5.0 and Node 24.21.0, ranking 8,000 candidates
produced about 383 operations/s and 2.69 MB of native GC allocation per
operation, and 153 operations/s in Melange. The native strict same-prefix
workload allocated 88 bytes per candidate. Parsing and instantiating 4,000
same-name nested fields took about 1.1 ms and allocated 5.6 MB per operation
on native. That workload took about 63 ms before lazy coordinate shifts.

### Lint core

| Upstream source | OCaml module | Core coverage and remaining integration |
| --- | --- | --- |
| `lint/src/lint.ts` | `Codemirror_ml_lint.Lint` | Diagnostic identity, severity, actions, content marker segmentation and mapping, traversal, position resolution and navigation. Linter scheduling, gutter, panel, tooltips, commands and decorations in View remain pending. |

Both native and Melange run all seven isolated upstream diagnostic cases
and ten supplemental cases in `test/upstream/lint/test_diagnostic.ml`.
The supplemental cases exercise diagnostic identity, overlap seams and
same-position ordering, position mapping for actions, points and clipped
ranges, UTF-16 offsets, navigation and a localized-edit work bound.
[Pinned upstream test](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/test/test-lint.ts)

The document adapter supplies the length and logical line-break lookup.
The change adapter implements biased `Simple` and `TrackDel` position
mappings and `touchesRange` classifications. The host dispatches actions
using the resolved current range and renders diagnostic decorations. The
typed constructor returns `Invalid_range` for negative or inverted bounds.
Publication handles endpoints beyond the current document length.

Position mapping shares untouched subtrees and applies a constant offset to
uniformly shifted subtrees. Ordered traversal tracks active identities with
scratch storage proportional to the maximum simultaneous membership. Dense
publication still stores each marker's membership and rendering can generate
many distinct segments. Action lookup by identity can scan the marker set.

Run `dune exec test/perf/lint/native_runner.exe`,
`dune build @lint-melange-perf` and `dune build @lint-melange-allocation` to
measure one local insertion with 4,096 or 32,768 markers and traversal of
512 overlapping diagnostics. The insertion workload makes 504 and 508
position mapping calls, respectively, on a virtual ten-million-unit document.
In the 32,768-marker case, native measured approximately 250,000 edits/s
and 43.8 kB of allocation per edit. The Melange run measured approximately
44,000 edits/s. The dense traversal allocated approximately 119 kB per
operation on native.
