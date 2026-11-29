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


> Scope note: `legacy-modes`, legacy entries in `language-data`, StreamLanguage
> compatibility used to host those modes, and CodeMirror 5-era compatibility are
> explicitly excluded from the supported product scope. Rows documenting existing
> experiments are historical evidence, not remaining required work.

The scaffold contains native and Melange smoke tests. Coverage for the
runtime regexp primitive, Unicode primitives, streamparser/language slices,
commands/search slices, rectangular selection, Lezer Common, Merge/Collab computation, State core, typed identity infrastructure, view input primitives, autocomplete/lint cores, runtime utility dependencies, highlighting/theme primitives, and LSP client foundations are recorded below.

For each port, record the upstream tests and their corresponding OCaml tests,
with the verification status on both platforms. Record the upstream package
and TypeScript module paths alongside their OCaml counterparts, with the
reason for any module merge or split. Record any approved omission
with the upstream test file and name, the reason, the equivalent invariant
covered, and the approval reference.

### Validated case ledger

This table counts exact pinned registrations by their recorded status. See the
[OCaml case ledger](../test/oracle/codemirror-ocaml-coverage.json) and
[validation instructions](../tooling/oracle/README.md#ocaml-case-coverage) for
case evidence and unresolved mappings. Missing includes existing fixtures that
still need a case-by-case mapping. The package notes below describe the
implementation slices and their recorded runs.

<!-- BEGIN GENERATED OCAML CASE COVERAGE -->

| Upstream workspace | Covered | Adapted | Blocked | Missing |
| --- | ---: | ---: | ---: | ---: |
| state | 172 | 0 | 0 | 0 |
| view | 122 | 271 | 0 | 0 |
| language | 11 | 2 | 0 | 0 |
| commands | 152 | 48 | 0 | 0 |
| search | 49 | 0 | 0 | 0 |
| autocomplete | 0 | 1 | 0 | 0 |
| lint | 0 | 7 | 0 | 0 |
| collab | 0 | 24 | 0 | 0 |
| merge | 0 | 31 | 0 | 0 |
| lsp-client | 0 | 27 | 0 | 0 |
| lang-javascript | 22 | 0 | 0 | 0 |
| lang-python | 16 | 0 | 0 | 0 |
| lang-go | 13 | 0 | 0 | 0 |
| lang-html | 17 | 0 | 0 | 0 |
| lang-sql | 56 | 0 | 0 | 0 |
| lang-xml | 17 | 0 | 0 | 0 |
| lang-markdown | 57 | 0 | 0 | 0 |
| lang-liquid | 26 | 0 | 0 | 0 |
| lang-less | 21 | 0 | 0 | 0 |
| lang-jinja | 37 | 0 | 0 | 0 |
| **Total** | 788 | 411 | 0 | 0 |

<!-- END GENERATED OCAML CASE COVERAGE -->

### CodeMirror setup presets

[`packages/codemirror`](../packages/codemirror) mirrors `src/codemirror.ts`
from `codemirror` 6.0.2. The public library `codemirror-ml.codemirror`
exports the shared `Editor_view` and typed `basic_setup` and `minimal_setup`
extensions. The [preset specification](specs/codemirror-setup.md) records
registration order, keymap order, and duplicate extension semantics.

The upstream package has zero executable registrations. The supplemental
[shared suite](../test/upstream/codemirror_setup/setup_cases.ml) registers
three cases for OCaml native and Melange/Node. It covers the View alias,
keymap grouping and precedence, repeat installation, and editor defaults.
Separate [native retained](../test/native/codemirror_setup/retained_setup.ml)
and [Chromium](../test/melange/codemirror_setup/browser_setup.ml) regressions
exercise host integration and preset reconfiguration. Native rendering is
verified with the repository's retained reference host. These tests do not
compare pixels or exercise a native desktop toolkit.

### State core

`packages/state` exposes `codemirror-ml.state` and the
`Codemirror_ml_state` namespace. These modules correspond to revision
6.7.6 of upstream State.

| Upstream source | OCaml modules | Reason for a split or adaptation |
| --- | --- | --- |
| `index.ts` | `Codemirror_ml_state` | Public package namespace |
| `text.ts` | `Text` | Text, logical lines, and cursors share one interface. Long logical lines use a private rope of bounded UTF-16 chunks. `line_bounds` and `line_bounds_at` expose the geometry of upstream `line` and `lineAt` without materializing line text. |
| `change.ts` | `Change.Desc`, `Change.Set` (`Change_desc`, `Change_set`) | Separate description and payload-bearing types use the same private `Change_sections` algorithms. |
| `selection.ts` | `Selection`, `Editor_selection`, `Selection_range` | A nonempty selection and one range have separate interfaces under the selection module. |
| `rangeset.ts` | `Range_set`, `Range_value`, `Range` | Typed values carry a comparison family. Builder, cursors, spans, and comparison stay in Range_set. |
| `state.ts`, `extension.ts` | `Editor_state` | The editor config uses labeled arguments, and `Editor_state.command` carries the state and typed transaction dispatch. |
| `facet.ts` | `Facet`, `State_field`, `Compartment`, `Extension`, `Precedence` | Public identities have explicit types. A private `State_core` implementation shares the recursive state, field, facet, and transaction representation. |
| `transaction.ts` | `Transaction`, `Annotation`, `State_effect` | Typed keys separate effect and annotation payloads. Transaction specs keep the distinctions between selection, effects, and annotations. |
| `config.ts` | `Config` | Heterogeneous values use typed field keys and explicit equality. Conflicts return `Result.t`. |
| `char.ts`, `charcategory.ts`, `column.ts` | `Char`, `Char_category`, `Column` | Code-point, grapheme, and column operations reuse the shared Unicode types. |

The following cases use the exact titles from the upstream case ledger. Dune
runs a shared OCaml test suite through both the native compiler and Melange.

| Upstream test | OCaml test under `test/upstream/state/` | Native | Melange/Node |
| --- | --- | ---: | ---: |
| `test-change.ts` | `test_change.ml` | 40/40 | 40/40 |
| `test-charcategory.ts` | `test_char_category.ml` | 3/3 | 3/3 |
| `test-facet.ts` | `test_facet.ml` | 22/22 | 22/22 |
| `test-rangeset.ts` | `test_range_set.ml` | 47/47 | 47/47 |
| `test-selection.ts` | `test_selection.ml` | 4/4 | 4/4 |
| `test-state.ts` | `test_editor_state.ml` | 27/27 | 27/27 |
| `test-text.ts` | `test_text.ml` | 29/29 | 29/29 |
| Total upstream | | **172/172** | **172/172** |
| Supplemental | UTF-16 surrogates, sharing, line bounds, mapping, and config composition | 6/6 | 6/6 |

`dune build @state-benchmarks` runs an opt-in native benchmark and checks
facet recomputation counts. In one run, local editing allocated 6,028 bytes per
edit at 4,096 lines and 6,220 at 65,536 lines. Change composition allocated
684 bytes per input edit at 1,024 and 8,192 input edits per set. Splitting a
single 524,288-unit line at 256 positions fell from about 1.06 MB per edit to
3.8 KB per edit once ChangeSet stopped materializing the original line.
Construction of 8,192 fully overlapping ranges fell from 25.5 µs to 0.64 µs
per range with indexed first-fit layer placement. In 2,000 alternating no-op
and document-changing updates, the document-dependent provider ran 1,001
times (including creation), and its facet combined twice (definition default
and creation). Timing measurements depend on the machine.

The shared release benchmarks `state/line-bounds-by-number` and
`state/line-bounds-at` query one long line in a document of short neighboring
lines. Both lookups follow cached outer-tree metadata and never descend into
the line's content rope. Median nanoseconds per query across seven samples
of 500,000 queries on an Apple M4 Pro VM (OCaml 5.5.0, Melange 7.0.1-55,
Node 24.21.0) were:

| Queried line (UTF-16 units) | Document (UTF-16 units) | Native by number | Native by position | Melange by number | Melange by position |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 32,768 | 41,975 | 20.3 | 20.2 | 59.1 | 59.8 |
| 262,144 | 335,863 | 22.8 | 21.5 | 67.5 | 62.6 |
| 2,097,152 | 2,686,967 | 25.0 | 24.5 | 71.1 | 70.4 |

Native allocated 48 bytes per query in all six cases. The Node harness reports
throughput and checksums. The native and Melange checksums matched at each
size.

The shared state engine uses an injectable float millisecond clock and
defaults to zero. Callers can pass `wall_clock_ms` from the native or Melange
adapter to use wall-clock time. Arbitrary boxed values use OCaml identity as
the default facet and field comparison, so callers that need value comparison
supply it explicitly. Language data names are generative typed keys. JSON
values use the OCaml `Json` tree with lossless UTF-16 strings. Out-of-order
RangeSet builder inputs are rejected according to the documented sorted input
contract. RangeSet updates and mapping spills can still visit many layers
when ranges overlap heavily. Mapping uses non-strict first-fit placement in
spill encounter order, followed by the mapped original layers. A future
optimization must preserve that placement and layer order.

## Typed identity

| Upstream source module | OCaml package modules | Identity coverage |
| --- | --- | --- |
| [`state/src/transaction.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/transaction.ts) | `Codemirror_ml_state.Transaction`, `State_effect`, `Annotation` | State effect and annotation types |
| [`state/src/facet.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/facet.ts) | `Codemirror_ml_state.Facet`, `State_field`, `Compartment` | Facet, state field and compartment types |
| [`view/src/extension.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/src/extension.ts) | `Codemirror_ml_view.Extension.View_plugin` | Plugin definition identity and typed instance values |

Both packages use the shared OCaml `Codemirror_ml_typed_key` primitive for
heterogeneous values. A physical key identity check guards the type witness,
including when independently loaded Melange bundles mint the same numeric UID
and constructor tag.

Native OCaml and Melange run shared State witness and View plugin projection
checks and five compile-fail fixtures against the published packages. A Node
regression test verifies identity isolation across bundled copies of both
packages. Full per-editor plugin lookup and lifecycle will live in `Editorview`
and remain part of the View port.

## JavaScript runtime primitive

| Upstream boundary | OCaml module | Scope |
| --- | --- | --- |
| ECMAScript `RegExp`, used by `search/src/regexp.ts`, language modules and legacy modes | [`Codemirror_regexp`](../src/regex/README.md) | A shared typed interface for the JavaScript runtime primitive, with separate native and Melange engines. The search cursor in `search/src/regexp.ts` and the search query and replacement policy in `search/src/search.ts` retain their own upstream module boundaries. |

The [differential regexp tests](../test/regexp/README.md) cover the runtime
primitive with 126 cases and 641 checks per backend. Native and Melange match
Node 24.21.0 on all checks, including zero-width matches inside surrogate
pairs and case-insensitive Unicode set intersection with ASCII. The CodeMirror
package counts above track direct upstream tests.

### Streamparser and language slices

The language package exposes its State and Lezer integration through
`Codemirror_ml_language`. Native and Melange execute the same fixtures.

| Upstream source | OCaml correspondence | Native | Melange (Node) |
| --- | --- | --- | --- |
| `streamparser/src/stringstream.ts` | `codemirror-ml.streamparser` → `String_stream`. Its `Text` aliases the shared lossless `Utf16` type. Column counting stays here because the upstream stream counts UTF-16 units, including paired surrogates. | 8 supplemental cases pass | 8 supplemental cases pass |
| `streamparser/src/index.ts` | The Dune package wrapper re-exports `String_stream` and `Stream_parser`. The latter holds the typed callback configuration extracted from the TypeScript entry point. | Built | Built |
| `language/src/stream-parser.ts` | `Stream_parser` implements the generic StreamLanguage driver with packed token trees, typed tokenizer checkpoints, ranged input, viewport scheduling, and indentation replay. | 7 upstream cases and 1 supplemental case pass | Same |
| `language/src/indent.ts` | `Indent` implements State services, Lezer strategies, range edits and input transactions. Input rules use typed UTF-16 match predicates. | 2 upstream cases and supplemental tests pass | Same |
| `language/src/fold.ts` | `Fold` uses State effects and persistent `Range_set` values for headless fold storage and lookup. View will project these ranges to decorations. | 2 upstream cases pass | Same |
| `language/src/language.ts` | `Language` provides State facets, immutable tree snapshots, nested language data, descriptions, and the host-facing worker. `Parse_context` holds resumable parsing and fragments. `Doc_input` adapts persistent editor text. | Supplemental tests pass, including 2 adapted ParseContext cases | Same |

| Upstream suite | OCaml tests in `test/upstream/language/` | Native | Melange (Node) |
| --- | --- | ---: | ---: |
| `test-fold.ts` | `test_fold_state.ml` | 2/2 | 2/2 |
| `test-syntax.ts` | `test_indent_state.ml`, `test_language_state.ml` | 2/4 direct, 2 adapted | 2/4 direct, 2 adapted |
| `test-stream-parser.ts` | `test_stream_language.ml` | 7/7 | 7/7 |

The two ParseContext cases use Common parsers and a controllable clock to
verify document parsing, budgeted progress and fragment reuse. Their exact
`Script(VariableDeclaration(...))` tree assertions and wall-clock thresholds
require a generated JavaScript grammar and its external tokenizers. The
language adapter already uses the integrated Lezer LR runtime and has a
separate fixture for language data, parser wrappers and top-rule selection.
The fold transactions and JSON assertions run without a view. The worker
lifecycle, content attributes, fold placeholders, gutter interaction and
line-block commands require the View host. See the
[language case map](research/codemirror-language-test-mapping.md) for the
individual case names and dependencies.

Additional upstream differential runs verified 332 indentation
configurations, 10,336 rendered strings and 40,000 DocInput chunk and read
operations.

`String_stream` takes positive integer tab sizes. Its regex and Unicode
lowercase matcher callbacks require the corresponding host behavior for upstream
parity. A local differential run against Streamparser 6.0.0 on Node covered
65,536 BMP code units for indentation and whitespace and 32,000 seeded stream
operations, with Node's regex and Unicode lowercase used as callback providers.
Another 32,000 seeded checks verified the linear substring search and
indentation cache on mutated lines against the same release.
The typed tokenizer configuration requires start and copy callbacks to specify
the OCaml state representation. The Language driver consumes its metadata and
token-merging flag when building Lezer trees.

`Language.Description` takes typed adapters for ECMAScript UTF-16 text
operations and serialized async execution. The native and Melange tests use
controllable async completions and verify first-match order, shared in-flight
loads, cached success and retry after failure. `Language.Data` uses generative
State keys. EditorState facets and Lezer mounted-language queries supply
ordered contributions by position.

Run `dune build --force @streamparser-perf` to measure repeated-prefix substring
search, cached indentation queries, token slicing with advancing columns,
and prepared regular expression prefixes at 8,192 and 32,768 code units.
The benchmark checks elapsed-time and allocation
scaling. It reports OCaml allocated bytes and Node/V8 sampled allocated bytes
separately. Token slices are constant-time views of the existing immutable line.
Token columns advance incrementally with start offsets. Line indentation is
computed once per assigned line. Extra substring search space is bounded by
the pattern length and single-unit searches use constant extra space.

### Language data

`packages/language-data` exposes `codemirror-ml.language_data` and the
`Codemirror_ml_language_data` namespace. It mirrors the 6.5.2
`src/language-data.ts` module at `e0a0578fc1d1d678bec348fd409d0100a834be34`.
It reuses `Codemirror_ml_language.Language_description` for discovery and
load caching. Its text adapter uses shared UTF-16 substring search and
ECMAScript lowercasing. The Python filename predicate preserves upstream case-sensitive matching
for BUCK and BUILD. The catalog shares immutable metadata and keeps an
independent load cache per description. Filename and name matching retain
the upstream declaration order for its 33 modern descriptions.

A native or Melange host instantiates `Make (Async)` and can pass its own
typed resolver to `languages ~load ()`. The base `default_loader` returns
`Unavailable` for requests without a provider. The optional
`codemirror-ml.language_data.builtin` library supplies bundled modern
providers. Reuse the catalog to retain per-description load caches. The
host's async implementation controls completion timing.

The pinned release registers zero upstream Node and browser cases. The
shared contract case checks all 33 ordered rows and their typed requests,
every declared alias and extension, filename and fuzzy matching, shared
pending loads, retry after a recoverable error, and caching after success.

Regenerate the fixture using the ESM builds in the pinned upstream oracle
workspace:

```sh
node test/upstream/language-data/generate_oracle.mjs "$ORACLE_WORKSPACE/language-data" \
  | diff - test/upstream/language-data/oracle_cases.ml
```

### Legacy modes

`Codemirror_ml_language.Stream_parser.define_legacy` installs a mode in
EditorState through the integrated StreamLanguage driver. The raw mode
callbacks also run independently. `indent_number` exposes the upstream
numeric callback for modes with fractional columns or `NaN`. The editor's
indentation services use integer columns.

The [CSV ledger](../test/oracle/codemirror-legacy-mode-coverage.csv) enumerates
all 103 pinned upstream module files, runtime exports, corresponding OCaml
exports, status, and retained Native and Melange test evidence. A complete
row has all runtime exports and passing fixtures sampled from the pin.
There are 97 complete modules, five with deliberate progress fixes, and one
partial module (Pug). Velocity and LiveScript are both complete.

- The shallow copies of Clojure, Common Lisp, Cypher, C-like, D, Go, Groovy,
  Stylus, Verilog, TL-Verilog and VHDL preserve observable changes to shared
  state. Ceylon also shares its interpolation continuation across independently
  started states.
- TOML consumes U+2028 after a quote, where the pinned tokenizer hangs.
  XQuery consumes an unfinished quoted EQName through the end of its line,
  where the pinned tokenizer loops at end of input. EBNF, PEG.js and Spreadsheet
  consume raw ECMAScript line terminators in tokenizer states where the
  upstream fallback can loop.
- Pug's JavaScript attribute probe differs on some malformed expressions.
  For example, the port styles `b` as an attribute after `-x ** 2`,
  while the pinned implementation keeps it in the JavaScript value.
- A direct Brainfuck token call at end of line raises `Invalid_argument`.
  GAS raises the same exception on `constructor` and `__proto__`, where
  upstream fails when the stream driver consumes the non-string style.

### Unicode primitives

| Upstream | Released behavior covered | Native | Melange (Node) |
| --- | --- | --- | --- |
| `@marijn/find-cluster-break` `1.0.4` ([`098961685c964055851434a40cbffb815057cc06`](https://code.haverbeke.berlin/marijn/find-cluster-break/commit/098961685c964055851434a40cbffb815057cc06)) | `test/test-cluster.js` → `test/unicode/test_unicode.ml`, 5/5 cases. Additional cases cover backward and interior offsets, optional extenders, isolated surrogates and table boundaries. | Pass | Pass |
| `@codemirror/state` `6.7.6` | `src/char.ts` code-point helpers and `src/column.ts`. The release has no direct tests for these helpers. Supplemental cases cover surrogate halves and pairing, whole clusters, tab overshoot, strict misses and the difference in tab advancement between counting and finding. | Pass | Pass |
| Unicode `17.0.0` and ECMAScript | NFKD including Hangul and canonical combining order. Locale-independent lowercase including expanding mappings and contextual final sigma. Unicode Default Simple Case Folding uses the `C` and `S` rows of `CaseFolding.txt`. Each operation preserves isolated surrogate code units. | Pass | Pass |

The portable UTF-16 API uses `None` for an absent code point or a strict
column miss (upstream `NaN` and `-1`, respectively). Columns take positive
integer tab sizes and integer coordinates. UTF-8 conversion reports malformed
data and preserves arbitrary UTF-16 via the separate code-unit codec.

The optional Unicode differential runner uses Node 24.21.0 (Unicode 17.0),
`@codemirror/state@6.7.6` and `@marijn/find-cluster-break@1.0.4`. It matches
both emitted JavaScript and the native executable against 20,034 official
normalization rows (five inputs each), all 1,114,112 individual code points
for NFKD, lowercase and simple fold, and 4,103 mixed strings for normalization,
casing, grapheme navigation and columns. The navigation corpus checks both
directions, both extender settings, neighboring out-of-range offsets, tab sizes
1, 2, 4 and 8, and strict and non-strict column lookup.

See [Unicode verification and benchmarks](research/unicode-verification.md)
for the reproducible commands and performance measurements.

### Commands, search, and rectangular selection

| Upstream runtime suite | Native | Melange/Node | Retained fixtures |
| --- | ---: | ---: | --- |
| Commands `test-commands.ts` | 61/61 | 61/61 | [48 direct State tests and 13 with an injected indentation service](../test/upstream/commands_state/test_commands_state.ml) |
| Commands `test-history.ts` | 47/47 | 47/47 | [Production State history traces, including the State field JSON round trip](../test/upstream/commands/test_history.ml) |
| Commands `test-comment.ts` | 35/35 | 35/35 | [34 cases across paired delimiters and one with injected mixed-language data](../test/upstream/commands_state/test_commands_state.ml) |
| Commands `webtest-commands.ts` | 41/57 | 41/57 | [57/57 in Chromium](../test/upstream/commands_view/browser/browser_commands.ml). The fake host skips 14 layout/widget cases and 2 locale-dependent segmentation cases. |
| Search `test-cursor.ts` | 29/29 | 29/29 | [String cursor on the State rope](../test/upstream/search/test_search_core.ml), [production regexp cursor](../test/upstream/search/test_regexp_upstream.ml) |
| Search `test-query.ts` | 16/16 | 16/16 | [String queries](../test/upstream/search/test_search_core.ml) and [regexp queries](../test/upstream/search/test_regexp_upstream.ml) against production State |
| Search `test-selection-match.ts` | 4/4 | 4/4 | [Selection-match transactions](../test/upstream/search/test_search_actions.ml) |

The command and comment suites also run 11 supplemental integration groups
for selection mapping, transaction metadata, read-only state, UTF-16, and
custom line separators. When moving lines drops the main range and its numeric
index would be out of bounds, the port keeps the last surviving range as main.
Upstream carries the original numeric index into selection creation.

History also runs ten supplemental behavior cases and nine production State
integration cases per backend. These cover resolved transaction filters and
extenders, typed effect inversion, replay, JSON rebasing, and lone surrogate
round trips. The [Chromium history bridge test](../test/melange/browser_commands_search.ml)
verifies that undo and redo cancel the browser default before dispatch, and
that empty history still cancels the native event. The History extension uses
the existing State clock or an explicit `Transaction.time` annotation for
time-based grouping.
The [history benchmark](../test/perf/history/bench.ml) checks trimming and
full undo/redo in a one-million-unit document.

Search uses the shared regexp interface backed by QuickJS in native builds and
the host RegExp in Melange. It compiles with `gmu` and adds `i` for
case-insensitive queries. Native and Node 24.21.0 accept up to 32,767 explicit
captures. The native parser grows group-name buffers and nesting stacks with
the pattern. The [regexp compatibility notes](../src/regex/README.md) document
engine resource ceilings and the remaining parser differences.
Both targets run four
[production search integration cases](../test/upstream/search/test_search_state.ml),
five source-derived regexp cursor policy groups, and a regexp navigation trace.
They also run four [Search View integration groups](../test/upstream/search_view/search_view_cases.ml)
and [24 goto-line parser rows and a dialog lifecycle test](../test/upstream/goto_line/goto_line_cases.ml).
Chromium exercises the [default Search panel](../test/melange/browser_commands_search.ml)
and [goto-line form](../test/upstream/goto_line/browser/browser_goto_line.html),
including retained input, query commits on change and key release, scoped key
bindings, and programmatic submission with a value change between submission
and the result microtask. Search
6.7.3 registers no upstream browser or goto-line cases.

The view release has zero named rectangular-selection or crosshair cases. The
[source-derived suite](../test/upstream/view/rectangular_selection/test_rectangular_selection.ml)
checks 12 projection fixtures in both directions, drag rebasing, gesture
entry, and transitions for four modifiers. The pure core returns the upstream
fallback ranges for the state layer to validate.

#### Source module correspondence

- `commands.ts` maps to `Command_descriptor`, `Command_pure_edit`, and
  `Command_state`. The first two modules hold command identity, keymap order,
  and edit planners. `Command_state` builds production State transactions
  and resolves logical commands, including those from `Comment`, which maps to
  `comment.ts` and reads comment tokens through language data.
  `Command_view` implements visual commands and the default, standard, Emacs,
  and History bindings. `Command_syntax` uses active Language syntax and
  bracket services.
  `history.ts` maps to `History`. Its typed State field, configuration and
  effect-inversion facets, and replay annotations use `History.Make` with the
  production change and effect algebra. The State field uses State's JSON
  codecs for changes, mappings, and selections. `State_history` exposes the
  headless Collab-compatible undo and redo entry points through the same
  field, effect facet, and replay annotation.
- Search `cursor.ts` maps to `Search_cursor`. `regexp.ts` maps to
  `Regexp_cursor` and `Search_regexp`, separating portable cursor progression
  from the typed engine contract. `search.ts` maps to `Search_core`,
  `Search_actions`, `Search_state`, and `Search_view`. The split separates
  query semantics, State transactions, and retained View integration.
  `selection-match.ts` maps to `Selection_match` and the State selection
  commands in `Search_state`, with visible match decorations in `Search_view`.
  `goto-line.ts` maps to `Goto_line`. `Search_text` exposes a bounded UTF-16 reader
  over shared chunks of the production `Text` rope with indexed physical line
  bounds. Regexp cursors retain the line or multiline subject needed for
  assertions and captures. The [search benchmark](../test/perf/search/search_workloads.ml)
  measures bounded literal and regexp searches and full literal scans at two
  document sizes.
- View `rectangular-selection.ts` maps to `Rectangular_selection` in the view
  package, including the crosshair reducer.

#### Integration contracts

- Syntax-aware commands use an active language where installed. The original
  language-specific State fixtures still use injected language services.
  Locale-dependent segmentation is supplied by the host. Melange uses
  Chromium's `Intl.Segmenter`; native hosts without a segmenter use the
  character-category fallback.
- Search custom panels use the typed `Panel_ui` control and event contract.
  Upstream custom panels accept arbitrary DOM nodes and lifecycle callbacks,
  which the typed control model does not expose. Supply rectangle pointer hit
  tests and crosshair styling from each host.

### View input and State transactions

The shared modules are in `codemirror-ml.view` and exported by
`Codemirror_ml_view`. The source comparisons used
[view HEAD 8a90c7f](https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8)
and the release revisions above. The differences in the inspected view input
files between HEAD and the release affect Android selection handling. The
browser adapter targets the release behavior.

| Upstream module | Shared OCaml module | Responsibility |
| --- | --- | --- |
| `src/keymap.ts` | `Keymap` | Typed shortcuts, platform variants, scopes, precedence, catch-alls, chord state, and event effects. A State facet orders registered binding groups and caches compilation by platform. Typed callbacks receive the latest State and can synchronously dispatch original transactions. |
| `src/input.ts` composition and `src/domobserver.ts` notifications | `Input` | Composition lifecycle, timing directives and key suppression, and composition history tags. Reads State selection and read-only policy and turns a multiline start deletion into an `input` State transaction. Flush scheduling remains host-owned. |
| `src/domchange.ts` | `Domchange` | Local UTF-16 region diff, default input and selection-only State transactions, memoized default input-handler callback, atomic cursor placement, replace-selection, and composition fan-out. Normalized payloads use State `Text` and ranges use State `Selection_range`. |
| `src/input.ts` mouse and touch handlers, with selection rules from `state/src/selection.ts` | `Pointer` | Default click and drag selection, modifiers, drag arbitration, touch suppression, and scroll intent. Uses State selection/ranges, grapheme/character policy, transaction filters and change mapping. The split keeps geometry and hit testing separate from mutation observations. |
| `src/input.ts` clipboard and drag/drop handlers | `Clipboard` | Copy text plus optional cut, direct or fallback paste, and text or file drop. Entry points take State snapshots and return State transactions with typed selections, user events, and scroll intents. State facets order input/output filters. The separate module accepts a fresh snapshot after asynchronous transport. |

#### Test mapping

[`test/upstream/view_input`](../test/upstream/view_input) runs the same 39
display-free fixture groups in native OCaml and under Melange on Node.
Browser fixture references below identify the assertions adapted into the
shared suites.

| OCaml suite | Groups | Upstream coverage |
| --- | ---: | --- |
| `input_keymap_test` | 8 | Six source-derived groups retain grammar, platform, scope, precedence, catch-all, layout and chord coverage. Two State groups adapt the upstream `insertTab`, `selectAll` and `cursorDocEnd` commands to verify real edit and selection dispatch, UTF-16 offsets, live State after a declining callback, facet precedence and compilation reuse, and a pending chord across reconfiguration. Three catch-all and layout traces were also executed directly against the pinned TypeScript. |
| `input_composition_test` | 14 | Eight reducer/diff groups retain the original `webtest-domchange.ts` replacement and backspace cases, `webtest-composition.ts` fan-out and rapid composition cases, and platform timing checks. Six groups now assert real State transactions. They adapt ambiguous Backspace, CRLF/custom separator insertion, selection replacement sharing a prefix and suffix, handler interception, read-only edits, composition at secondary cursors, edits before their cursors, same-node suppression, and undo after rapid restart. Source-derived assertions also cover lone surrogates, multiline start predeletion, late input annotations, atomic cursor association, pure selection focus/origin, and adjacent/reversed selection mapping. |
| `input_pointer_test` | 9 | The four `state/test/test-selection.ts` cases for the primary range, sorting and merging, adjacent cursors, and merge direction share one fixture group. Eight gesture groups derive from `src/input.ts` and cover click, grapheme grouping by character category, visual/logical line selection, extension and additional ranges, drag arbitration, touch suppression, atomic adjustment, and scroll intent. State cases cover transaction filters, input-typing gesture cancellation, and active gesture remapping through UTF-16 edits. |
| `input_clipboard_test` | 8 | Eight source-derived groups now use production State snapshots and check document, selection, association and transaction metadata. Cases cover cross-editor linewise copy/paste, same-start insertion/deletion, marker lifecycle, linewise cut and implicit selection mapping, custom separators, URI fallback and lone surrogates, drag source remapping, drop boundaries, and delayed file results. |

Development comparisons against the pinned TypeScript covered 132,374 short
`findDiff` inputs and 200,640 normalized replacement inputs. A separate native
comparison of this adapter against the State reference matched 9,972
composition transactions and 4,000 replace-selection transactions. The
committed suites exercise representative cases from those comparisons.

#### Retained browser integration

`Editor_view` owns the input state, pointer gesture, chord identity and
selection origin. The Melange `Editor_host` wires the browser event listeners
to those controllers and maps committed changes into the transfer and
EditContext adapters.

| Upstream source | Melange modules | Host responsibility |
| --- | --- | --- |
| `domobserver.ts`, `domchange.ts` | `Dom_reader`, `Editor_host` | Observe browser mutations, read affected text and selection windows in UTF-16, and send edits through `Domchange` and `Editor_view`. Renderer writes are ignored by the observer. |
| `input.ts`, `docview.ts`, `buildtile.ts` | `Editor_host`, `Editor_render` and shared `Doc_view` | Route beforeinput, keyboard, composition and pointer events. Retain the active native text node where it fits the rendered text run and parent. Synchronize selection while respecting focus, composition and Android deferral. |
| `input.ts` clipboard and dragging | `Editor_transfer` | Interpret clipboard and drag payloads, maintain active drag source mapping, and pass synchronous and asynchronous transfer results through State transactions. |
| `editcontext.ts`, Android behavior in `domobserver.ts` | `Editor_edit_context`, `Editor_mobile` | Keep a bounded native EditContext text window and selection synchronized, publish geometry and composition formatting, and defer selection writes while Chrome Android owns the selection gesture. |

Create one keymap context per host environment and one identity per editor.
Resolve `Keymap.state_map` at the start of each key event. Keep command handles
and binding group lists stable to preserve dispatch deduplication and compiler
cache identity. Route composition key suppression before normal keymap
dispatch. Apply each transaction synchronously (including those from a
declining command) so the next callback sees updated State. Use
`prevent_default` for the upstream `runScopeHandlers` return value and apply
`stop_propagation` independently. The typed shortcut parser rejects empty
segments.

The [View case inventory](view-web-case-coverage.md) maps the pinned release
titles to each fixture. Chromium adaptations exercise 27 DOM-change scenarios
(20 also through the retained host listeners), all seven view event scenarios
and 15 composition scenarios. The native and Melange/Node fake host exercises
the State portion of 18 DOM-change and 16 composition scenarios, including
four composition scenarios that still need browser assertions. Transfer and
EditContext have supplemental Chromium tests. These adapters have no dedicated
cases in the pinned View suite.

| Area | Remaining integration and verification |
| --- | --- |
| EditorView lifecycle | Custom `mouseSelectionStyle`, browser-level undo through production history and the remaining display-dependent pointer and scroll scenarios. |
| Browser DOM and rendering | Eleven composition cases require better native node and ancestor retention across decoration, widget and wrapper changes. Reproduced selection loss in Chromium when a highlight appears over active plain text or when composing across the edge of a highlighted word. Four State-tested cases still need native node retention across line splits. Virtual-gap select-all normalization, touch-specific wrapped cursor association and renderer-driven draggable-widget lookup are pending. |
| Browser/mobile input | Device verification of Android selection handles, system IME and soft-keyboard behavior. Safari and Firefox event timing, legacy fallback behavior and browser-specific autocorrect and wrapped-line cases need dedicated environments. |
| Browser/native transport | Trusted OS clipboard and drag events, and native toolkit delivery of normalized input to the shared editor host. |

#### Native throughput and allocation

Run `opam exec -- dune exec bench/view_input/view_input_bench.exe`. The
benchmark preconstructs input snapshots and reports one operation or complete
chord per measurement. These sample results use arm64 macOS and OCaml 5.5.0.
The retained-host integration rerun measured 8,744 B per localized DOM edit
and State transaction in a 4,096-unit line and 10,632 B in a 4,000,000-unit
line. This benchmark measures the native transaction path. Chromium DOM reads
and browser allocations are outside the benchmark.

| Workload | Operations/s | Allocated bytes/op |
| --- | ---: | ---: |
| Diff 64 UTF-16 units | 3,022,475 | 88 |
| Diff 4,096 UTF-16 units | 49,091 | 88 |
| Detect edit in 64 UTF-16 units | 2,284,019 | 824 |
| Detect edit in 4,096 UTF-16 units | 48,382 | 824 |
| Composition plan, 4 ranges | 19,127,618 | 872 |
| Composition plan, 32 ranges | 2,670,375 | 7,144 |
| Local DOM edit and State document, 4,096-unit line | 1,289,801 | 8,736 |
| Local DOM edit and State document, 4,000,000-unit line | 774,228 | 10,624 |
| IME transaction and State document, 4 ranges | 460,144 | 19,416 |
| IME transaction and State document, 32 ranges | 28,143 | 181,480 |
| IME transaction and State document, 256 ranges | 1,792 | 2,119,531 |
| Linewise paste and State document, 4,096-unit line | 1,836,224 | 5,072 |
| Linewise paste and State document, 4,000,000-unit line | 2,098,201 | 5,072 |
| Compile 256 bindings | 17,597 | 289,640 |
| Compile 512 bindings | 7,092 | 619,736 |
| Dispatch one key | 24,309,732 | 688 |
| Dispatch a 65-stroke chord | 147,544 | 46,768 |

Diff cost scales with the observed region and copies only the detected
insertion. The composition planning benchmark checks that every document read
is one UTF-16 unit in a virtual four-million-unit document. The transaction
benchmarks include applying the changes to persistent State Text.
Composition, linewise paste, and logical triple-clicks use line bounds without
materializing the line. Double-click word grouping still materializes the
affected logical line. Sorted independent edits are batched, while interacting
composition edits retain State's general `change_by_range` semantics and cost.
The keymap shares prefixes and keeps one
catch-all list per scope. Pending chords retain a compiled prefix node and
replay their path when the compiled map changes. Host text extraction and
JavaScript allocation are outside the benchmark.

### Autocomplete

| Upstream source | OCaml module in `Codemirror_ml_autocomplete` | Editor integration |
| --- | --- | --- |
| `completion.ts` | `Completion` | Typed source, context and result contracts, static lists, syntax-tree gates, regexp helpers and picked annotations. |
| `filter.ts` | `Filter` | Strict and fuzzy matching, scores and UTF-16 highlight spans. |
| `state.ts`, `config.ts` | `State`, `Config` | Field publication and replay, range tracking, ranking, selection and config facets. |
| `view.ts` | `View` | Queries, cancellation, stale-result rejection, keymaps, commit characters and application. |
| `tooltip.ts`, `theme.ts` | `Tooltip`, `Theme` | Windowed listbox, ARIA, retained rows, selected-row reveal, sections and measured completion info. |
| `snippet.ts` | `Snippet` | Parser, transaction effects, linked fields, decorations, pointer selection and command navigation. |
| `word.ts`, `closebrackets.ts` | `Word`, `Closebrackets` | Bounded document word completion, text-input pairing and paired Backspace command. |
| `index.ts` | `Codemirror_ml_autocomplete` | Dune's library namespace exposes the typed modules. |

One upstream Mocha registration contains 38 named scenarios. All 38 run
through EditorView in native OCaml, Melange/Node and Melange/Chrome, using a
controllable clock for deterministic asynchronous cases. Chrome also checks
both upstream DOM observations directly: the selected option's text after
refinement (line 240) and tooltip identity across an edit before the completion
range (line 286). The pinned final-stop scenario (line 423) also runs against
the snippet reducer. The scenario ledger records exact upstream titles,
lines and fixture links. [Pinned upstream test](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts) · [Scenario ledger](../test/oracle/codemirror-autocomplete-scenario-coverage.json)

Supplemental coverage includes eight completion fixtures and eleven snippet
fixtures. `test_completion_match.ml` adds 32 matcher fixture groups with
88 candidate checks. Eight of those groups isolate matcher behavior from
scenarios already counted above. The remaining 24 cover strict matching,
case folding, score boundaries, UTF-16 spans and matcher reuse.

The shared Unicode library provides full-string case conversion for UTF-16
matching, including isolated surrogates. Melange uses JavaScript
`localeCompare`; native hosts can provide a matching comparator and
otherwise use case-folded UTF-16 ordering. State supplies transaction
classification, biased position mapping, range composition, line-separator
normalization, picked annotations and snippet selections.

The retained Chrome fixture also verifies measured keyboard paging, mouse
application, bracket insertion and Backspace, and closing on focus loss.
The list window uses explicit clickable overflow rows. Upstream uses CSS
pseudo-elements and hit-tests list padding against row bounds. Completion
info and tooltip placement use shared host geometry. Cross-engine styling,
clipping, IME and touch input have no live coverage here. Native selected-row
reveal requires a scrollable overlay surface and the current native adapter
does not scroll it.

The completion reducer preserves ready-state identity when an unrelated
edit leaves the range and mapped result unchanged. The `needs_rerank`
predicate mirrors upstream invalidation using result identity, range
touches, selection and publication. Ranking uses linear temporary storage
for stable sorting and compaction. Ordered section indices bound lookup
cost even when names share long prefixes. Tooltip rendering caches the
rendered window and avoids reconciling its rows on unrelated transactions.
Word completion scans at most 50,000 UTF-16 units and keeps at most 2,000
unique words. Multi-range application shares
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
produced about 401 operations/s and 2.69 MB of native GC allocation per
operation, and 187 operations/s in Melange. Application across 256 cursors
produced 54,523 native and 28,842 Melange operations/s. The native strict
same-prefix workload allocated 88 bytes per candidate. These measurements
exercise computation outside host rendering and async scheduling.

### Lint

| Upstream source | OCaml modules in `Codemirror_ml_lint` | Responsibilities |
| --- | --- | --- |
| `lint/src/lint.ts` | `Lint`, `Lint_core`, `Lint_editor`, `Lint_style` | Public exports, persistent diagnostic storage and mapping, typed editor integration and style rules. The split lets the diagnostic model run without a view. |

All seven pinned Node cases run on native and Melange/Node. The editor
fixtures test the production lint state field and typed decoration set.
The pure diagnostic runner additionally runs the seven original
adaptations and ten supplemental checks. Deterministic host fixtures cover
panel, hover, gutter and scheduling behavior. The Chrome fixture covers
inline range and point markers, gutter hover, panel focus and keyboard
navigation, action dispatch and focus restoration. There is no live native
UI or mobile browser coverage. [Pinned upstream test](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/test/test-lint.ts) · [Retained browser fixtures](../test/melange/autocomplete_lint/browser_editor.ml)

Editor integration includes timed and cancellable sources, batched publication,
stale-result rejection, configurable filters, navigation and actions at the
latest resolved diagnostic range. The State adapter supplies biased
`Simple` and `TrackDel` mappings and logical line-break lookup. The typed
constructor returns `Invalid_range` for negative or inverted bounds.
Publication handles endpoints beyond the current document length.

Position mapping shares untouched subtrees and applies a constant offset to
uniformly shifted subtrees. Ordered traversal tracks active identities with
scratch storage proportional to the maximum simultaneous membership. Dense
publication still stores each marker's membership and rendering can generate
many distinct segments. Action lookup by identity can scan the marker set.
The local-insertion benchmark uses 504 position mappings and 9 range
queries at 4,096 markers, and 508 mappings and 17 queries at 32,768 markers.
These measurements cover persistent diagnostic storage and mapping.

Run `dune exec test/perf/lint/native_runner.exe`,
`dune build @lint-melange-perf` and `dune build @lint-melange-allocation` to
measure one local insertion with 4,096 or 32,768 markers and traversal of
512 overlapping diagnostics. The insertion workload makes 504 and 508
position mapping calls, respectively, on a virtual ten-million-unit document.
In the 32,768-marker case, native measured approximately 250,000 edits/s
and 43.8 kB of allocation per edit. The Melange run measured approximately
44,000 edits/s. The dense traversal allocated approximately 119 kB per
operation on native.

### Runtime utility dependencies

Versions follow the upstream npm lock. Each upstream runtime source maps to a
single native, bytecode, and Melange Dune library within its package directory.

| Upstream package | Release source | Upstream source → OCaml |
| --- | --- | --- |
| `crelt` | [1.0.7, `86f0f8a`](https://code.haverbeke.berlin/marijn/crelt/commit/86f0f8a7ebc3a8655aa55c307e5f2d97c72c2d46) | `index.js` → `packages/crelt/crelt.ml` (`Crelt`) |
| `style-mod` | [4.1.5, `016e312`](https://code.haverbeke.berlin/marijn/style-mod/commit/016e312a96913014ac794434ab777cbd2c5c0344) | `src/style-mod.js` → `packages/style-mod/style_mod.ml` and `platform/melange/style_mod_dom.ml` |
| `w3c-keyname` | [2.2.8, `5ea93b0`](https://github.com/marijnh/w3c-keyname/commit/5ea93b04bb62230c7de4165e3a9b5c840f05cd44) | `index.js` → `packages/w3c-keyname/w3c_keyname.ml` (`W3c_keyname`) |

#### crelt

The pinned release has no checked-in suite. The shared native and Melange
contract in `packages/crelt/test/test_crelt.ml` covers 23 typed cases with
expected host call sequences checked against the pinned npm package. These
include element reuse, source-order attributes and properties, null omission,
nested children, and partial progress when a host operation raises.

`Crelt.create` takes a typed target, attributes and children. Host callbacks
realize document creation and DOM mutations. A dynamic JavaScript adapter
owns variadic argument classification, property enumeration and getters, and
the exact timing of errors for unsupported dynamic children. These behaviors
are outside the portable contract.

#### style-mod

All 13 cases from upstream `test/test-style-mod.js` map to entries with the
same labels in `packages/style-mod/test/style_mod_test.ml`. The upstream suite
passed at the pinned revision. Both native and Melange run the same OCaml
cases plus a registry contract covering module identity, cascade order, and
nonce updates. The repeatable `@style-mod-perf` benchmark measures no-op and
reorder mounts at 1,000 and 10,000 modules on both runtimes, with allocation
counters on native.

The upstream file's `StyleModule` compiler and portable `StyleSet` order are
kept in `Style_mod`. CSS input is a typed, ordered spec with serialized scalar
values. Invalid nested properties return a typed error. Class names use the
upstream prefix and sequence scoped to the OCaml runtime. The adapter consumes
compiled modules and converts UTF-8 CSS to browser strings. The portable
registry drives both style-tag text replacement and the indexed CSSOM
insertions used by constructed sheets.

`test/melange/browser_style_mod.ml` uses real Chromium under
`@melange-browser-tests`. It covers first-child placement, reuse and
reattachment, style-tag text and cascade order, initial and live nonce updates,
ShadowRoot fallback, and a non-ASCII selector. The constructed-sheet path
covers shared cascade and reorder across roots, retention of old CSSOM rules,
attachment order and preservation of existing sheets, reattachment, isolation
by owning document in an iframe, and partial insertion on a CSSOM error.
Browser coverage is Chromium on macOS. CSP enforcement, other browser engines,
and EditorView theme/highlight installation remain unverified.

#### w3c-keyname

The pinned release has no checked-in suite. The shared contract in
`packages/w3c-keyname/test/keyname_parity.ml` runs on native and Melange and
covers the base and shifted lookups, browser detection, modifier branches,
and UTF-16 key length. An additional differential run compared 451,977
results per backend against the pinned npm release on native, bytecode, and
Melange.

The adapter provides navigator and keyboard-event data. On Melange, key and
navigator strings use JavaScript string encoding; on native they use UTF-8
with WTF-8 for isolated surrogates. Legacy tables are read-only lookup
functions in OCaml. Dynamic JavaScript object and property coercion is
outside the typed contract.

## Highlighting and One Dark slice

| Upstream source | OCaml counterpart | Scope and integration gaps |
| --- | --- | --- |
| [`@lezer/highlight/src/highlight.ts`](https://code.haverbeke.berlin/lezer/highlight/src/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5/src/highlight.ts) (`1.2.5`) | `lezer/highlight`, `codemirror-ml.lezer_highlight` | Tag identity, built-in vocabulary, modifier fallback, scoped and standard class matching, typed style selectors, and UTF-16 tree and text highlighting. Tree fixtures cover inheritance, opacity, packed nodes, replacement mounts and overlays. |
| `@codemirror/language/src/highlight.ts` | `packages/language/highlight.ml`, `codemirror-ml.language` | Pure `Highlight_style`, default rules and active-registration selection. Scope predicates live on registrations so this slice can consume future Common node types and language data identities. CodeMirror facets, CSS style-module installation, arbitrary highlighter extensions, and the incremental tree decoration plugin are pending. |
| `@codemirror/view/src/theme.ts` and the `EditorView.theme` entry point in `src/editorview.ts` | `packages/view/theme.ml`, `codemirror-ml.view` | Semantic targets cover the One Dark selectors and compose the dark-mode flag. The theme descriptor covers the portion of `EditorView.theme` that defines its input. The view still needs extension registration, arbitrary selector handling, selector scoping, generated classes, and base theme rules. |
| `style-mod` (`4.1.5`) declaration input | `packages/style-mod/style_spec.ml`, `codemirror-ml.style-mod` | The explicit declaration subset gives both language and view the same style values. It covers properties used by the ported rules. `Style_mod` compiles generic and nested styles, and the Melange host mounts compiled modules. Connecting the theme and highlight descriptors to the editor's style lifecycle is pending. |
| `@codemirror/theme-one-dark/src/one-dark.ts` | `packages/theme-one-dark/one_dark.ml`, `codemirror-ml.theme_one_dark` | Preserves all 16 palette entries, 19 ordered editor rules, 16 ordered highlight specs, and theme-before-highlighter composition. The descriptor stream will need conversion to state extensions and rendering. |

Adapters consume a rule's semantic target and ordered declarations. The web
adapter needs to map the targets to their scoped selector paths, including
the focused editor's direct scroller and selection layer, tooltip arrow
pseudo-elements, and the autocomplete list's direct selected item. Native
rendering needs equivalent target conditions and property precedence. A
highlight adapter uses style-local rule indices to identify generated rules,
emits their declarations in definition order, and separately preserves the
ordered tag matches including duplicates. Recompute the active highlighter
selection when the resolved registrations or effective theme change, and use
that selection when resolving scopes at syntax-tree roots.

The pinned One Dark and Lezer Highlight packages have no dedicated upstream
test cases. The `test/parity/highlight` suite checks package data and theme
matching. The `test/upstream/lezer_highlight` suite uses expected results from
`@lezer/highlight@1.2.5` and `@lezer/common@1.5.7` to verify the complete
tag vocabulary and class fallback, selector precedence and modes, scope and
span callback order, clipping, mounted-tree traversal, and UTF-16 text
callbacks on native OCaml and Melange/Node. Its `oracle.mjs` script regenerates
the expectations. The shared case count tracks the original upstream suites.
Parser-to-highlight validation for generated syntax trees requires the Lezer
LR runtime and language-specific generated tables and highlight rules. The
fixture trees exercise the Highlight callbacks through the same Common
cursor APIs. Browser computed styles and native theme rendering require their
respective UI adapters.

The sample benchmark exercises One Dark tag matching with reused inputs,
including a tag with 32 modifiers, and keeps matcher construction outside
the timed loop. Matcher tables are immutable. A lookup inspects only
registered variants along the tag's base ancestry. It allocates no tag
variants or modifier power sets. Run native throughput and OCaml allocation
measurement and Melange throughput measurement respectively with:

```sh
opam exec -- dune exec test/perf/highlight/native/run.exe
opam exec -- dune build @melange-highlight-perf
node _build/default/test/perf/highlight/melange/output/test/perf/highlight/melange/run.js
```

The `highlight/packed-selectors` case in the shared performance harness
measures streamed highlighting across 16,384, 65,536, and 262,144 tokens.
It reuses packed blocks of alternating tags with parent selectors and checks
the emitted span count. Use the native and Node commands in
[benchmark conventions](benchmark-conventions.md#run-the-harness) with
`--case highlight/packed-selectors --iterations 32 --warmup 8 --samples 7 --retention`.

Release-build medians from an Apple M4 Pro VM with OCaml 5.5.0,
Melange 7.0.1-55 and Node 24.21.0:

| Tokens per tree | Native million tokens/s | Native bytes/token | Melange million tokens/s |
| ---: | ---: | ---: | ---: |
| 16,384 | 11.54 | 0.28 | 2.80 |
| 65,536 | 11.27 | 0.27 | 2.79 |
| 262,144 | 11.23 | 0.27 | 2.81 |

The 16-fold input increase took 16.45 times as long on native and 15.94
times as long on Melange. Post-GC heap growth was 16 bytes in each native
case and 16 to 19,104 bytes across the Node cases. The Node performance
adapter reports post-GC heap growth and leaves per-batch allocation unset.

## `lsp-client` 6.3.1

The Dune library is `codemirror-ml.lsp_client` in `packages/lsp-client`.

| Upstream source | OCaml module | Scope |
| --- | --- | --- |
| `src/client.ts` | `Client`, `Json_rpc`, `Protocol` | The lifecycle, notification routing, sync policy, and workspace mappings stay in `Client`. The envelopes and typed LSP descriptors are split out so they can be reused and validated independently of any runtime or editor. |
| `src/workspace.ts` | `Workspace`, `Plugin` | Persistent synchronized snapshots and staged changes stay in Workspace. Plugin owns the view registry and gives the host typed file-open and transaction hooks. |
| `src/pos.ts` | `Pos` | UTF-16 position conversions over an editor-supplied document index. `Pos.Snapshot` is a standalone line index for callers without an editor document. |
| `src/plugin.ts` | `Plugin` | EditorView lifecycle, workspace attachment, transaction synchronization, UI callbacks, and typed command bindings. |
| `src/text.ts`, `src/theme.ts` | `Text`, `Theme` | Lossless editor strings and documentation rendering use a host Markdown callback and the production Lezer parser/highlighter. The base style passes through a typed host mount callback. |
| `src/completion.ts` | `Completion` | Completion queries, source and popup state, mapped edits, and snippets reuse the Autocomplete core. The host renders the popup and provides platform collation. |
| `src/definition.ts`, `src/formatting.ts`, `src/references.ts`, `src/rename.ts` | `Definition`, `Formatting`, `References`, `Rename` | View commands and workspace edits dispatch typed transactions. The host presents rename prompts and reference panels and can display unopened files. |
| `src/diagnostics.ts` | `Diagnostics` | Configurable client capability, notification handler, and editor extension. Published ranges map from the synchronized document into current lint state and inline decorations. The 500 ms quiet timer synchronizes local edits. |
| `src/hover.ts`, `src/signature.ts` | `Hover`, `Signature` | Requests, triggers, anchored payloads, and key bindings run in EditorView. The host supplies hover hits and renders tooltips. |
| `src/index.ts` | `Codemirror_ml_lsp_client`, `Support` | Dune's package namespace exposes the typed modules. Support bundles the default editor extensions, bindings, and diagnostics client setup. |

The [upstream webtest file](https://code.haverbeke.berlin/codemirror/lsp-client/src/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed/test/webtest-client.ts)
is paired with shared native and Melange/Node suites in `test/lsp-client` and
`test/lsp-client-editor`. The upstream `test/server.ts` fixture is adapted to a
deterministic fake transport and clock. The second suite runs real EditorView
transactions against typed fake UI hosts. The [case ledger](../test/oracle/codemirror-ocaml-coverage.json)
records the assertion and environment adaptations.

| Upstream webtest lines | Cases | Native | Melange |
| --- | --- | --- | --- |
| 43, 48, 55, 64, 74, 83 | Connect, open, update, multiple changes, close, multiple files | Pass | Pass |
| 94, 109 | Mapping and mapping across syncs | Pass | Pass |
| 126, 136, 146, 164 | Invalid method, custom notification, unhandled notification, send exception | Pass | Pass |
| 195, 203 | Positions to and from LSP coordinates | Pass | Pass |
| 154, 210 | Warning and error labels, classes, and top placement through the dialog host | Adapted | Adapted |
| 179, 185 | Markdown rendering then sanitation, fenced-code highlighting through a test language and production Lezer highlighting | Adapted | Adapted |
| 219, 234, 251 | Rename through typed prompt submission, rename across concurrent edits, and formatting | Adapted | Adapted |
| 261, 285, 301, 318 | Completion selection and documentation, snippet escaping, additional edits, and mapping while the popup is open | Adapted | Adapted |
| 343, 363 | Hover request, anchor and highlighting from a typed document hit, and signature selection and active-parameter HTML | Adapted | Adapted |

Additional shared checks cover surrogate pairs and lone surrogates, the
incremental sync cutoff, request cancellation and timeouts, connection failure
and recovery, JSON-RPC optional values, EditorView open/edit/sync/close and theme
mount, diagnostics versioning and auto-sync, formatting under concurrent edits,
definition navigation, and references panel selection and disposal.

Integration assumes immutable document and ChangeSet snapshots, an indexed
UTF-16 line API with normalized LF separators, and a continuous ChangeSet
history while mapping positions for an open URI. Adapters supply JSON text
serialization (including lone-surrogate escapes), transport framing, and a
serialized scheduler. Negotiated server encodings are visible
through `Protocol.position_encoding`. Wire positions use UTF-16 as in 6.3.1.
Passing a request handle replaces upstream's parameter-object identity
for cancellation. The handle only sends a cancellation notification.

The OCaml JSON-RPC codec validates envelopes, including response payload
presence. The upstream fixture sometimes omits `result` when a handler returns
JavaScript `undefined`. The adapted fixture sends an explicit JSON `null`.
Transport errors are reported through typed outcomes and events. Disconnect
settles outstanding work, and failed request sends release their timers
immediately. Upstream 6.3.1 can leave these requests or initialization promises
pending and retains its transport reference after disconnect.

Browser-only observations still require a UI host. These include dialog and
form DOM, focus and submission, tooltip and reference panel mounting, pointer
hit testing and placement, completion documentation DOM, and visual styling.
LSP commands use the shared EditorView keymap with the normalized keyboard
events published by both host adapters. UI hosts supply the panel, tooltip,
and completion surfaces and mount the base style in the appropriate root.
They supply the Markdown engine and sanitizer, resolve language parsers and
highlighting, and deliver hover hits. Without a Markdown engine,
documentation displays escaped text.
Fixtures at lines 185 and 343 use deterministic keyword/string tokenizers.
Full Marked and JavaScript grammar behavior, browser completion focus/IME and
pointer behavior, empty snippet placeholders, and unified scheduling across
multiple asynchronous completion sources remain parity gaps. Browser-specific
Unicode casing and collation require a host adapter.

Formatting checks the affected ranges against the request snapshot and maps
untouched edits once. A touched range invalidates the entire response. This
corrects the upstream implementation's second offset mapping after an edit.
References outside the request snapshot use the workspace document for preview
and the opened view's document for navigation. Like 6.3.1, rename applies the
`WorkspaceEdit.changes` form, and definition navigation uses the server's first
`Location`.

The editor cases use the repository's real EditorView state and plugin
lifecycle with simulated server replies. WebSocket/stdio framing, actual
server implementations, and live server-to-editor behavior remain unverified.

`dune build @lsp-perf @lsp-perf-melange` runs a localized edit, sync, and mapping
benchmark for 4 KiB and 1 MiB documents and a workspace with 1,024 open files.
The workspace workload uses prebuilt, structurally shared snapshots and
instruments full-document serialization. The EditorView workload measures real
transactions, workspace synchronization, and position mapping with a detached
render host. The timed loops exclude initial opening and external framing and
assert a one-byte patch per edit. Native reports OCaml heap allocations per
edit. Melange reports sampled V8 heap allocations in a separate pass.

## Lezer Common

| Upstream package | Release | Commit | Port status |
| --- | --- | --- | --- |
| `@lezer/common` | `1.5.7` | [`885cff0d1b1623eb4c684ae2dda0e14624cb4543`](https://code.haverbeke.berlin/lezer/common/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543) | Runtime foundation, 34/34 upstream behavior and performance cases exercised on native and Melange |

| Upstream source | OCaml modules in `lezer/common` |
| --- | --- |
| `tree.ts` | `Tree` owns tree storage, mounts, and traversal. `Syntax_node`, `Tree_cursor`, and `Node_weak_map` re-export typed views of its shared internal node representation. `Node_prop`, `Node_type`, `Node_set`, `Tree_buffer`, `Tree_build`, and `Range` split the remaining upstream types and algorithms into typed interfaces. This puts building on top of tree storage and avoids recursive module dependencies. |
| `parse.ts` | `Parser`, `Input`, `Fragment`, and `Partial_parse` represent the corresponding interfaces and algorithms. `Parser_id` lets mounts retain parser identity while keeping the dependency from `Parser` to `Tree` acyclic. |
| `mix.ts` | `Mix`, including the `parse_mixed` wrapper and nested scanning, ranges, and fragment reuse. |
| `index.ts` | Dune generates the wrapped `Lezer_common` namespace for the public library `codemirror-ml.lezer_common`. |

| Upstream tests | OCaml suite | Native | Melange and Node |
| --- | --- | ---: | ---: |
| `test/test-tree.ts` | `test/upstream/lezer_common/tree_cases.ml` | 28/28 | 28/28 |
| `test/test-tree.ts`, `TreeCursor › isn't slow` | `tree_cases.ml` benchmark using the pinned fixture and >10,000 nodes/ms threshold | 1/1 | 1/1 |
| `test/test-mix.ts` | `test/upstream/lezer_common/mix_cases.ml` | 5/5 | 5/5 |

Use `dune runtest` and `dune build @melange-tests` for the deterministic
cases and supplementary invariants. The five mixed cases use OCaml fixture
parsers. The Lezer LR suite also runs ten mixed cases using pinned generated
grammars.

Use `dune build @lezer-common-benchmark @lezer-common-melange-benchmark`
for cursor throughput and single-node rewrite throughput. The native rewrite
benchmark also compares per-edit allocation at 32 and 65,536 siblings.
Persistent rewrites copy only the affected child chunks. Untouched packed
records share backing storage and retain their weak cache keys.

To link this library into a Melange application, include
`codemirror-ml.weak_identity_map_melange` in the emission stanza or
entry library. The native implementation defaults to `Ephemeron.K1`.
Melange uses JavaScript `WeakMap`.

Mixed parsing applies mounts to a new tree so published trees remain
immutable. During scanning, a descendant callback can still see a packed
parent where upstream has already materialized it. The tree returned from
the parse contains the materialized nodes. `Node_type.match_` returns typed
values and accepts an explicit `~accept` predicate for callers that rely on
JavaScript truthiness.

## Lezer LR

| Upstream package | Release | Commit | OCaml implementation |
| --- | --- | --- | --- |
| `@lezer/lr` | `1.4.13` | [`df257eb6`](https://code.haverbeke.berlin/lezer/lr/commit/df257eb65972a2eefef4c938108c6a0a5363eef5) | [`codemirror-ml.lezer_lr`](lezer-lr-runtime.md) |
| `@lezer/generator` | `1.8.1` | [`fb36fac8`](https://code.haverbeke.berlin/lezer/generator/commit/fb36fac862d045f012c45b0162c8cd826e5529c0) | Pinned fixture generation and runtime expectations |

| Upstream tests | OCaml suite | Native | Melange and Node |
| --- | --- | ---: | ---: |
| Generator `test/test-parse.ts` | [Direct runtime port](../tooling/lezer_lr/generator/README.md), including incremental and mixed parsing | 31/31 | 31/31 |
| Generator `test/test-cases.ts` | [Pinned v14 fixtures](../tooling/lezer_lr/generator/README.md) from 49 runnable grammar files | 86/86 | 86/86 |
| Language inventory | [Static v14 reference parses](../tooling/lezer_lr/static/README.md), including node spans, recovery, strict errors, and incremental identity | 23/23 | 23/23 |
| LR regression contracts | [Incremental work and context suite](../test/upstream/lezer_lr/bench/lr_work.ml), including strict-context mismatch and a 100,000-unit token | 4/4 | 4/4 |

The LR release points to the generator for its tests. The generator also
registers [17 grammar diagnostics and a test-file reader case](../tooling/lezer_lr/generator/README.md)
that produce no LR parse. The pinned JavaScript generator checks the original
diagnostics when regenerating fixtures. The OCaml generator remains outside
the runtime slice.

The 22-asset [language inventory](../test/oracle/codemirror-language-packages.json)
records the exact binding slot, source module, and export for each asset.
Raw reference parses for the following 16 assets require the listed
language-specific runtime bindings. See the inventory for their additional
highlight property sources.

| Asset | Required tokenizer, context, or specializer exports |
| --- | --- |
| `codemirror/lang-sql/sql` | `tokens` |
| `codemirror/lang-angular/angular` | `text`, `attrSingle`, `attrDouble`, `scriptAttrSingle`, `scriptAttrDouble` |
| `codemirror/lang-liquid/liquid` | `base`, `raw`, `comment`, `inlineComment` |
| `codemirror/lang-less/less` | `descendant`, `unitToken`, `argList` |
| `codemirror/lang-jinja/jinja` | `base`, `raw` |
| `lezer/cpp/cpp` | `rawString`, `fallback` |
| `lezer/css/css` | `descendant`, `unitToken`, `identifiers`, `queryIdentifiers`, `hashColor` |
| `lezer/go/go` | `trackTokens`, `semicolon` |
| `lezer/html/html` | `elementContext`, `scriptTokens`, `styleTokens`, `textareaTokens`, `endTag`, `tagStart`, `commentContent` |
| `lezer/javascript/javascript` | `trackNewline`, `noSemicolon`, `noSemicolonType`, `operatorToken`, `jsx`, `insertSemicolon` |
| `lezer/php/php` | `expression`, `interpolated`, `semicolon`, `eofToken`, `keywords` |
| `lezer/python/python` | `trackIndent`, `legacyPrint`, `indentation`, `newlines`, `strings` |
| `lezer/rust/rust` | `closureParam`, `tpDelim`, `literalTokens`, `logicAnd` |
| `lezer/sass/sass` | `trackIndent`, `indentation`, `descendant`, `interpolationEnd`, `unitToken`, `identifiers`, `spaces`, `comments`, `indentedMixins` |
| `lezer/xml/xml` | `elementContext`, `startTag`, `commentContent`, `piContent`, `cdataContent` |
| `lezer/yaml/yaml` | `indentation`, `newlines`, `blockMark`, `literals`, `blockLiteral` |

The raw Vue and frontmatter cases cover the v14 parsers. Their embedded
HTML, JavaScript, YAML, and Markdown require the associated language wrappers.
Complete package-level results depend on the language ports and their
highlight property sources.

Run `dune runtest` and `dune build @melange-tests` for the parity suites.
Run `dune build @lezer-lr-benchmark @lezer-lr-melange-benchmark` for timing
and allocation. For an edit in an 8,192-record document, both backends
reused 56,840 of 57,344 UTF-16 units and made 73 tokenizer calls, compared
with 8,193 on a clean parse.

| Backend | Clean parse | Incremental edit | Clean allocation | Incremental allocation |
| --- | ---: | ---: | ---: | ---: |
| OCaml 5.5.0 | 4.37 ms | 0.055 ms | 11.86 MB | 0.22 MB |
| Melange on Node 24.21.0 | 13.16 ms | 0.257 ms | 46.56 MB | 0.58 MB |

Allocation is measured with OCaml GC counters and estimated with V8
allocation sampling on Node. The suites guard tokenizer calls and physical
tree reuse independently of timing and sampling.

### JSON, Java, Lezer grammar, and WAST

The [wave-one specification](language-packages-wave-1.md) covers the parser
and editor extension contracts. The [language inventory](../test/oracle/codemirror-language-packages.json)
pins the following revisions and their v14 LR assets.

| Upstream module | Release and commit | OCaml package |
| --- | --- | --- |
| `@codemirror/lang-json/src/json.ts`, `src/lint.ts` | `6.0.2` at `ef0c630e` | `codemirror-ml.lang-json` |
| `@codemirror/lang-java/src/java.ts` | `6.0.2` at `a75c1020` | `codemirror-ml.lang-java` |
| `@codemirror/lang-lezer/src/lezer.ts` | `6.0.2` at `b963aba9` | `codemirror-ml.lang-lezer` |
| `@codemirror/lang-wast/src/wast.ts`, `src/wast.grammar` | `6.0.2` at `3739cffc` | `codemirror-ml.lang-wast` |
| `@lezer/json` | `1.0.3` at `a48f95d0` | `codemirror-ml.lezer_json` |
| `@lezer/java` | `1.2.1` at `76c6ff8c` | `codemirror-ml.lezer_java` |
| `@lezer/lezer` | `1.1.3` at `bd0f0b1b` | `codemirror-ml.lezer_grammar` |

The four CodeMirror packages have zero registered upstream cases. The
[Lezer grammar suite](../test/upstream/lang_package_grammars/grammar_cases.ml)
compares exact trees and UTF-16 spans for 24 JSON, 113 Java, and 23 Lezer
upstream file cases. It also runs the upstream Lezer workspace test pattern
on 14 pinned sibling grammar sources in strict mode. The wrapper suites run
on both native OCaml and Melange/Node.

| CodeMirror package | Supplemental cases | Scope |
| --- | ---: | --- |
| `lang-json` | 34 | 1 parser reference, 3 editor API checks, and 30 lint cases against Node 24.21.0 |
| `lang-java` | 5 | 2 parser and highlighting references and 3 editor API checks |
| `lang-lezer` | 3 | 2 parser references with contextual highlights and UTF-16 recovery spans, and 1 editor API check |
| `lang-wast` | 4 | 2 parser references, 1 editor API check, and 1 comment-command integration check |

The packages expose standalone `Language.Support` constructors. Java,
Lezer grammar, and WAST publish UTF-16 comment tokens on the existing
State key used by comment commands. JSON and WAST publish bracket metadata.
Automatic bracket insertion requires the shared close-bracket extension.
JSON lint diagnostic wording follows Node 24.21.0. Browser-specific wording
is unverified. The LR benchmark above measures the shared runtime.

### Merge editor and Collab state

See the [production State integration specification](research/codemirror-merge-collab-state-integration.md).

| Upstream source | OCaml implementation | Integration boundary |
| --- | --- | --- |
| `@codemirror/merge/src/diff.ts` | [`Codemirror_merge.Diff`](../packages/merge/diff.mli) in `codemirror-ml.merge` | The public [`Utf16`](../packages/merge/utf16.mli) support module supplies immutable code units and constant-time slices. Private `Merge_word_char` supplies Unicode 17 Alphabetic and Number properties used by the upstream JavaScript regular expression. |
| `@codemirror/merge/src/chunk.ts` | [`Codemirror_merge.Chunk`](../packages/merge/chunk.mli) in `codemirror-ml.merge` | `build`, `update_a`, and `update_b` consume production State text and change descriptions. Line bounds come from the rope without materializing the containing line, and diff slices use the shared UTF-16 representation. The generic `Chunk.Make` remains available. |
| `@codemirror/merge/src/merge.ts`, `src/deco.ts`, and `src/theme.ts` | [`Merge`](../packages/merge/merge.mli), [`Deco`](../packages/merge/deco.mli), and [`Theme`](../packages/merge/theme.mli) | State fields and navigation, viewport-scoped character and line decorations, gutter markers, unchanged folds, and alignment spacers. |
| `@codemirror/merge/src/mergeview.ts`, `src/unified.ts` | [`Mergeview`](../packages/merge/mergeview.mli), [`Unified`](../packages/merge/unified.mli), and the [Melange adapter](../platform/melange/merge/codemirror_merge_melange.mli) | Split states share incremental chunks. Unified editors retain the original in State and expose typed deleted widgets and controls. The Melange adapter mounts the split panes, shared scroll container, widgets, and gutters. Native hosts can consume the shared render model and invoke the same commands. |
| `@codemirror/collab/src/collab.ts`, `rebaseUpdates` | [`Collab.rebase_updates`](../packages/collab/collab.mli) in `codemirror-ml.collab` | Uses production State change and effect mapping. The caller supplies the ordered authority suffix from the submission's base version and stable client IDs. The generic `Collab.Make` remains available. |
| `@codemirror/collab/src/collab.ts`, client extension | [`Collab.collab` and `Collab.receive_updates`](../packages/collab/collab.mli) | State facet and field hold the configuration, confirmed version and persistent pending queue. Receive produces a State transaction with the upstream remote and history annotations. Pending edits retain their original transaction through remapping. |

| Upstream test file | OCaml test | Native OCaml | Melange/Node |
| --- | --- | ---: | ---: |
| `merge/test/test-diff.ts` | [`test_diff.ml`](../test/upstream/merge/test_diff.ml), 5 raw and 14 presentable registrations | 19/19 | 19/19 |
| `merge/test/test-chunk.ts` | [`test_chunk.ml`](../test/upstream/merge/test_chunk.ml), construction and both update directions through production State | 12/12 | 12/12 |
| `collab/test/test-rebasing-collab.ts` | [Authority fixtures](../test/upstream/collab/README.md#authority-fixture-mapping), nine scripted cases including rebased undo, and 100 seeded schedules grouped under the randomized case | 10/10 | 10/10 |
| `collab/test/test-collab.ts` | [Client fixtures](../test/upstream/collab/README.md#client-fixture-mapping), including history replay, transaction identity, reconfiguration, and shared effects | 14/14 | 14/14 |

Both runtimes also run three supplemental Merge diff cases and two State
chunk cases covering UTF-16 edits, chunk sharing, and overlapping windows.
The Collab fixtures apply updates through production State transactions and
the Commands history adapter. All 14 client cases and 10 authority
cases map to the native and Melange/Node runs as adaptations of the
upstream in-process simulators. The randomized authority case replaces
`Math.random` with 100 fixed OCaml seeds. Each schedule checks peer and
authority convergence after final delivery, and a failure prints the seed,
initial document, and executed event trace. The pinned test runs in the
upstream Node lane. Supplemental cases cover dropped and shifted
effects, absent versus present-empty effects, and UTF-16 edits through
receive and acknowledgement. Collab still needs delivery and dispatch in a
host editor and end-to-end client integration tests.

The Merge [editor integration spec](research/codemirror-merge-ui.md) tracks
15 supplemental UI cases on Native OCaml and Melange/Node: 1 navigation,
4 decoration, 4 split, and 6 unified. Four additional Melange/Chromium
cases exercise split geometry and revert, shared vertical scrolling, fold
expansion and gutter toggling, and unified deleted widgets and actions.
The split gutter case also checks that the line-number and fold columns from
`basic_setup` stay mounted in both panes when the change gutter is toggled.
One native retained-host case exercises mounting and releasing the unified
block and restoring the original text. The pinned Merge package registers
31 executable computation cases and no browser cases. The case ledger maps
all 31 to the Native OCaml and Melange/Node runs, with zero blocked or
missing upstream cases. Other browser engines and toolkit-specific native
controls, gutters and scrolling are unverified.
Unified deletion syntax highlighting uses the editor language parser and a
registered tag-to-class resolver. Long deletion fragments retain the pinned
line cutoff and clamp original-document offsets to the deleted fragment.

The two backends matched the pinned JavaScript diff and presentable diff on
16,000 generated well-formed UTF-16 pairs. A second corpus generated arbitrary
units and code-unit edits. Upstream completed 15,989 of 16,000 pairs. Of the
15,973 completed pairs with valid upstream results, 15 had a shape difference
in at least one mode. Upstream returned invalid ranges in 16 completed pairs
and hit the recursion limit on another 11. Both OCaml backends returned
valid reconstructing changes for all 16,000 pairs. Full mixed UTF-16 shape
parity remains open.

A generated Melange/Node comparison also matched 80 initial Chunk builds
and 480 incremental updates against the pinned JavaScript implementation.
The authority loop processed 100,000 submitted and 100,000 intervening
updates in a Melange/Node stack test with constant-cost fixture operations.
The production client queued and acknowledged 50,001 effect-only transactions
in a local stress run on each backend. The pending queue shares its lists
with earlier states and consumes acknowledgements from the front.
A local Melange/Node differential run against the pinned JavaScript Collab
implementation matched documents, pending changes, versions, and receive
annotations across 10,000 events in 100 seeded schedules with UTF-16 edits.

The OCaml diff returns precision with each call and requires an injected
clock for nonzero timeouts. This replaces upstream process-wide scratch state
and `diffIsPrecise()`. An override starts with precise output, while the
upstream override path can retain the previous call's precision. These
differences remain open for API compatibility review.

The [localized update benchmark](../test/perf/merge/README.md) checks
4,002 diff input units per one-unit replacement across two document sizes
and checks reuse of unaffected chunk records. Chunk updates also share the
unchanged list tail when the remaining coordinates are unchanged. The
list still traverses chunks up to the last affected region and updates
coordinates in the suffix when the document length changes. Both runtimes
check full-build equivalence on State ropes, including edits in lines as long
as 1,048,576 UTF-16 units. The native benchmark caps allocation at 64 KiB
for a localized update in those lines. The split editor regression test
observes 4,002 total diff input units on an equal-length local edit with
87,999 units in each pane and checks identity of the unaffected chunk.
Decoration tests check viewport invalidation, fold mapping, and spacer reuse.

On repeated seed matches, Diff builds a linear extension index for a seed
after direct extensions scan a full range's worth of units. The matching
order and first-occurrence tie rule are unchanged. With two distinct
endpoints around 32,000 matching spaces, this reduced a stress run of
the raw diff from seconds to milliseconds on both runtimes. The timeout
still follows the upstream checkpoints and is a best-effort budget.

### EditorView layout and rendering

| CodeMirror View module | OCaml module | Port scope |
| --- | --- | --- |
| `src/heightmap.ts` | `Codemirror_ml_view.Heightmap` | Sparse gap, text, and block nodes, balanced splices, block and line queries, measurement and estimated heights. |
| `src/decoration.ts` | `Codemirror_ml_view.Decoration` | Semantic decorations, widgets and range ordering for height layout. |

The upstream `@codemirror/view` package corresponds to `codemirror-ml.view` under
`packages/view`. The shared editor and rendering modules use typed host
callbacks. The platform adapters bind these callbacks to the Native surface
and Melange DOM. State's `Text.line_bounds` and `Text.line_bounds_at` supply
UTF-16 line geometry without materializing long lines.

| CodeMirror View module | OCaml module | Port scope |
| --- | --- | --- |
| `src/editorview.ts`, `src/extension.ts` | `Editor_view`, `View_update`, `View_plugin`, `View_event`, `Measure` | Transaction chains, plugin initialization and disposal, event ordering, measurements, update listeners, and host bindings. |
| `src/viewstate.ts` | `View_state`, `View_layout` | Viewports, visible ranges, selection windows, sparse heights, virtual line gaps, and scroll anchoring. |
| `src/docview.ts`, `src/buildtile.ts`, `src/tile.ts` | `Doc_view`, `Build_tile`, `Tile`, `Doc_view_index` | Retained rendering windows and UTF-16 tile resolution. Native and Melange each provide an `Editor_render` and an `Editor_host`. |
| `src/bidi.ts`, `src/cursor.ts`, `src/dom.ts` | `Bidi`, `Cursor`, `Scroll_target`, `Scroll_layout` | Bidirectional runs, grapheme and atomic-range motion, scroll alignment and snapshots. |
| `src/panel.ts` | `Panel`, `Editor_panel` | Panel ordering, reuse, lifecycle and mounting in the Native and Melange editor hosts. |
| `src/gutter.ts` | `Gutter`, Melange `Editor_gutter` | Shared marker semantics and browser gutter mounting with measured rows, fixed columns and pointer events. Native toolkit gutter mounting remains open. |
| `src/layer.ts`, `src/draw-selection.ts` | `Layer`, `Draw_selection`, Melange `Editor_layer` | Shared ordering, marker identity and selection geometry with browser mounting and custom cursor and selection layers. Native clients supply the drawing surface. |
| `src/tooltip.ts` | `Tooltip`, `Tooltip_manager` | Tooltip positioning, hover sources, and mounted surfaces in the Native and Melange editor hosts. |

All 24 display-free cases in [`test/test-heightmap.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/test-heightmap.ts)
have counterparts in [`test_height_map.ml`](../test/upstream/view/test_height_map.ml).
All 24 cases (118 assertions) passed on native OCaml and on Melange with Node,
along with nine supplemental invariants, via `dune runtest` and
`dune build @melange-tests`.

Of the 369 pinned View web cases, 98 run directly in Chromium and 271
have adaptations. The adaptations include 30 composition cases and 27
DOM-change cases exercised with synthetic Chromium input or a deterministic
host. Chromium verifies composition node retention through decoration,
widget and browser-created wrapper changes. The shared retained fixture
checks UTF-16 indexing and composition cleanup on Native OCaml and
Melange/Node, including a lone surrogate and an unaffected line. The
[exact case inventory](view-web-case-coverage.md) records each upstream title,
source line, status and corresponding suite. The generated OCaml coverage
table counts the 98 direct Chromium cases and 24 HeightMap cases together as
122 covered View cases.

The Melange adapter uses the existing DOM and Style_mod host, including
scoped editor and base themes. The tooltip suites exercise hover ordering and
cancellation, placement, portal relocation, theme updates, and disposal. Native
tooltip size changes use toolkit invalidation. Chromium fixtures cover DOM
mutation readback and repair with synthetic input. Trusted IME transactions
and Firefox and Safari behavior remain open. A Chromium adapter contract
verifies the fallback for a reduced VisualViewport. Real
mobile pinch and on-screen keyboard scenarios remain unverified. Native
per-line text direction and inline virtual gap sizing need toolkit support.
The pinned View test tree has no gutter case. A supplemental Chromium test
checks gutter row virtualization, fixed columns, scaled geometry, pointer
targeting and marker reuse and cleanup.
A supplemental Chromium layer and selection test checks scaled geometry,
marker identity, cursor blink, extension reconfiguration, and canceling
pending measurement when the editor state is replaced.

The bidi port detects a stalled reverse recursion with nested isolates and
retries that line with logical isolate order. The pinned upstream algorithm
failed to terminate on one of 20,000 differential samples. The port matched
all 19,999 returning samples and has a regression for the stalled input.

Document edits, decoration differences, and changed wrapper scopes narrow
reconstruction to impacted render intervals. Decorated lines and separate
render windows retain their unaffected subtrees at stable UTF-16 positions.
Retained subtrees keep their block, leaf and handle entries. The top-level
index still composes entries for the visible plan, and a shifted tile can
reuse its host handle after reconstruction. Unsafe crossing boundaries fall
back to rebuilding their containing scope.

The retained benchmark (`dune build @view-retained-perf-native` and
`@view-retained-perf-melange`) alternates one-code-unit edits and selection
marks on a 20,000-line document with 40,000 syntax marks, two 300-line
windows and one block wrapper. In 120 updates on macOS arm64, native took
3.87 ms and allocated 16.66 MB incrementally, and took 603.99 ms and
allocated 971.76 MB when rebuilding the visible plan. Melange on Node 24
took 21.01 ms and sampled 54.20 MB incrementally, and took 1,036.57 ms
and sampled 3.97 GB for rebuilding. The last update shares 593 top-level
tiles incrementally and zero in the rebuild on both runtimes. These
measurements use the same integer host. Chromium DOM identity is tested
separately.

A standalone Chromium 154 coordinate probe used the first 64 positions and
ran 12,000 hit-test and caret-rectangle pairs per batch after a 5,000-pair
warm-up. Three batches yielded medians of 243.2 ms on 120 short lines,
1,123.5 ms on a 16K-unit line, and 1,120.3 ms on a 1M-unit line. Post-GC
heap deltas were +75,504, +45,148 and +2,396 bytes respectively. The probe
measured the rendered window and did not collect an upstream baseline.

The [View performance suite](../test/perf/view/README.md) separates
throughput from allocation reporting and shares its workloads between native
OCaml and Melange. The timed edit uses a persistent arithmetic document
adapter so the benchmark measures View work independently of the State text
implementation. It keeps the local edit and measurement windows fixed while
scaling the document. The decoration workloads cover dense overlap and both
single-layer and multi-layer viewport sweeps.

In a macOS arm64 release run, building 4,096 fully overlapping ranges
allocated 1.77 MB per operation on native OCaml after indexing, compared with
674 MB before. Melange on Node 24 sampled 4.89 MB after indexing and 1.76 GB
before. Native allocation for a fixed single-layer viewport stayed at 536
bytes per sweep from 16,384 to 1,048,576 ranges. Multi-layer sweeps still
initialize one cursor per point-containing layer to preserve upstream ordering.
With the same 16 visible points, native allocation rose from 2.72 KB at 16
layers to 35.36 KB at 256 layers. The Melange estimates rose from 6.56 KB to
71.50 KB. A differential run matched upstream point ordering and clipping on
625 generated fixtures, including multiple sets and chunk boundaries.

Layers with exactly tied point keys can still trigger quadratic heap work.
The cursor reproduces the upstream heap's tie order by replaying the tie
swaps. In a separate Melange stress probe, emitting 256, 1,024, and 4,096
fully inclusive empty replacements at one coordinate took approximately
0.67 ms, 9.49 ms, and 157 ms respectively (best of five warm runs).
