# Upstream parity matrix

The [specification](specification.md#3-upstream-baseline) lists 37 CodeMirror
repositories. The table records their full release commits as resolved on
2026-11-29. Use these commits when porting behavior and tests. See
[upstream research](research/) for package inventories and parser and utility
dependencies.

The upstream harness inventory recorded 1,199 executable cases across 20
packages, with 745 Node cases in 35 files and 454 browser cases in 14 files.
These counts exclude additional Lezer and utility dependency suites. The test
file column follows the specification's package inventory (52 files).
The State suite runs 172 upstream cases on both platforms. Both platforms
also have build and runtime smoke tests.

| Upstream repository | Release | Commit | Test files (spec) | Port status |
| --- | --- | --- | ---: | --- |
| `state` | `6.7.6` | [`651084c8a322b3a19b2bb3e00eee7d4a61d641af`](https://code.haverbeke.berlin/codemirror/state/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af) | 7 | State core, 172/172 on both platforms |
| `view` | `6.44.2` | [`139478818ccfd18b2625d3b6a7e5449087065225`](https://code.haverbeke.berlin/codemirror/view/commit/139478818ccfd18b2625d3b6a7e5449087065225) | 13 | Not started |
| `language` | `6.13.1` | [`21a38068286652eceb17d8e02da88cbed52f8263`](https://code.haverbeke.berlin/codemirror/language/commit/21a38068286652eceb17d8e02da88cbed52f8263) | 3 | Not started |
| `streamparser` | `6.0.0` | [`9419d08a7c8559151f73545425e1953fb1d2e0f8`](https://code.haverbeke.berlin/codemirror/streamparser/commit/9419d08a7c8559151f73545425e1953fb1d2e0f8) | 0 | Not started |
| `commands` | `6.11.2` | [`2d2511920a7201ba65e3a9d86e5bd941aef8dc25`](https://code.haverbeke.berlin/codemirror/commands/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25) | 5 | Not started |
| `search` | `6.7.3` | [`d1153bef3f36e9576108f928f0bc3251ff7ba4c9`](https://code.haverbeke.berlin/codemirror/search/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9) | 3 | Not started |
| `autocomplete` | `6.20.4` | [`5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc`](https://code.haverbeke.berlin/codemirror/autocomplete/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc) | 1 | Not started |
| `lint` | `6.9.8` | [`f71583124fa13052d0ac1c5ead5813448a429353`](https://code.haverbeke.berlin/codemirror/lint/commit/f71583124fa13052d0ac1c5ead5813448a429353) | 1 | Not started |
| `collab` | `6.1.1` | [`b793fbc1992bdcad24e7c366b12b4c1e8d245327`](https://code.haverbeke.berlin/codemirror/collab/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327) | 2 | Not started |
| `language-data` | `6.5.2` | [`e0a0578fc1d1d678bec348fd409d0100a834be34`](https://code.haverbeke.berlin/codemirror/language-data/commit/e0a0578fc1d1d678bec348fd409d0100a834be34) | 0 | Not started |
| `merge` | `6.13.0` | [`d206cc871bf9f8bdaaa46e1030265da8bce468b5`](https://code.haverbeke.berlin/codemirror/merge/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5) | 2 | Not started |
| `lsp-client` | `6.3.1` | [`dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed`](https://code.haverbeke.berlin/codemirror/lsp-client/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed) | 2 | Not started |
| `basic-setup` (`codemirror` package) | `6.0.2` | [`76462c05acb10fe77e0f04edd7fcddfeb9987abd`](https://code.haverbeke.berlin/codemirror/basic-setup/commit/76462c05acb10fe77e0f04edd7fcddfeb9987abd) | 0 | Not started |
| `lang-javascript` | `6.2.5` | [`a202a000e8d3d107d1c340db933d9f09a828308a`](https://code.haverbeke.berlin/codemirror/lang-javascript/commit/a202a000e8d3d107d1c340db933d9f09a828308a) | 2 | Not started |
| `lang-java` | `6.0.2` | [`a75c10204fccf9b42d1172208a5eb7799a54c11e`](https://code.haverbeke.berlin/codemirror/lang-java/commit/a75c10204fccf9b42d1172208a5eb7799a54c11e) | 0 | Not started |
| `lang-json` | `6.0.2` | [`ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85`](https://code.haverbeke.berlin/codemirror/lang-json/commit/ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85) | 0 | Not started |
| `lang-cpp` | `6.0.3` | [`6abf50cbc667c1fcebbf37d6d70c8e159eb41090`](https://code.haverbeke.berlin/codemirror/lang-cpp/commit/6abf50cbc667c1fcebbf37d6d70c8e159eb41090) | 0 | Not started |
| `lang-php` | `6.0.2` | [`ce25655e29f32714d3f9b7b3732084445821907d`](https://code.haverbeke.berlin/codemirror/lang-php/commit/ce25655e29f32714d3f9b7b3732084445821907d) | 0 | Not started |
| `lang-python` | `6.2.1` | [`b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47`](https://code.haverbeke.berlin/codemirror/lang-python/commit/b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47) | 1 | Not started |
| `lang-go` | `6.0.1` | [`b6aa0b765989c9bc0924def77fdef2f25be5ca70`](https://code.haverbeke.berlin/codemirror/lang-go/commit/b6aa0b765989c9bc0924def77fdef2f25be5ca70) | 1 | Not started |
| `lang-css` | `6.3.1` | [`253b0baa868d87d0a57fd9e1ac5415b20881ccaf`](https://code.haverbeke.berlin/codemirror/lang-css/commit/253b0baa868d87d0a57fd9e1ac5415b20881ccaf) | 0 | Not started |
| `lang-sass` | `6.0.2` | [`ecf8367100b898a2ee8b0ba9fdeda787d0acced6`](https://code.haverbeke.berlin/codemirror/lang-sass/commit/ecf8367100b898a2ee8b0ba9fdeda787d0acced6) | 0 | Not started |
| `lang-html` | `6.4.12` | [`de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036`](https://code.haverbeke.berlin/codemirror/lang-html/commit/de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036) | 1 | Not started |
| `lang-sql` | `6.10.0` | [`62abf00f18da6146b8de63f654a48b0faabd9f7a`](https://code.haverbeke.berlin/codemirror/lang-sql/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a) | 2 | Not started |
| `lang-rust` | `6.0.2` | [`b78f62a7f3457c876f823460dc1123130a96ffa0`](https://code.haverbeke.berlin/codemirror/lang-rust/commit/b78f62a7f3457c876f823460dc1123130a96ffa0) | 0 | Not started |
| `lang-xml` | `6.1.0` | [`6fb53b56f59167def8d13f6838113c7f09c70984`](https://code.haverbeke.berlin/codemirror/lang-xml/commit/6fb53b56f59167def8d13f6838113c7f09c70984) | 1 | Not started |
| `lang-markdown` | `6.5.3` | [`7c1d1986d689b603d4e65e2b578a008321e764b4`](https://code.haverbeke.berlin/codemirror/lang-markdown/commit/7c1d1986d689b603d4e65e2b578a008321e764b4) | 1 | Not started |
| `lang-lezer` | `6.0.2` | [`b963aba946a100f1210ded02f4b39bef40019c12`](https://code.haverbeke.berlin/codemirror/lang-lezer/commit/b963aba946a100f1210ded02f4b39bef40019c12) | 0 | Not started |
| `lang-wast` | `6.0.2` | [`3739cffcc59c4c0a443ef78329a2b281fe71ab7c`](https://code.haverbeke.berlin/codemirror/lang-wast/commit/3739cffcc59c4c0a443ef78329a2b281fe71ab7c) | 0 | Not started |
| `lang-angular` | `0.1.4` | [`55bf1cdebf806484d223c694f8b84584a54d5794`](https://code.haverbeke.berlin/codemirror/lang-angular/commit/55bf1cdebf806484d223c694f8b84584a54d5794) | 0 | Not started |
| `lang-vue` | `0.1.3` | [`50efb40d5a538b9397953b4eb51d94d984ab9efa`](https://code.haverbeke.berlin/codemirror/lang-vue/commit/50efb40d5a538b9397953b4eb51d94d984ab9efa) | 0 | Not started |
| `lang-liquid` | `6.3.4` | [`2afa0e21101505fdf5f433c14c5f757f90115179`](https://code.haverbeke.berlin/codemirror/lang-liquid/commit/2afa0e21101505fdf5f433c14c5f757f90115179) | 1 | Not started |
| `lang-less` | `6.0.2` | [`a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c`](https://code.haverbeke.berlin/codemirror/lang-less/commit/a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c) | 1 | Not started |
| `lang-yaml` | `6.1.3` | [`1a5b4f7d1e5692181aa55c2dbad94da07b8ed944`](https://code.haverbeke.berlin/codemirror/lang-yaml/commit/1a5b4f7d1e5692181aa55c2dbad94da07b8ed944) | 0 | Not started |
| `lang-jinja` | `6.0.1` | [`e317d9b9da2ab0e04ad8f181348870ca44c18e1c`](https://code.haverbeke.berlin/codemirror/lang-jinja/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c) | 2 | Not started |
| `legacy-modes` | `6.5.5` | [`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`](https://code.haverbeke.berlin/codemirror/legacy-modes/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7) | 0 | Not started |
| `theme-one-dark` | `6.1.3` | [`5c4c69e48964fab6b3fbb2b60501533ff69d5238`](https://code.haverbeke.berlin/codemirror/theme-one-dark/commit/5c4c69e48964fab6b3fbb2b60501533ff69d5238) | 0 | Not started |

For each port, record the upstream tests and their corresponding OCaml tests,
with the verification status on both platforms. Record any approved omission
with the upstream test file and name, the reason, the equivalent invariant
covered, and the approval reference.

### State core

`packages/state` exposes `codemirror-ml.state` and the
`Codemirror_ml_state` namespace. These modules correspond to revision
6.7.6 of upstream State.

| Upstream source | OCaml modules | Reason for a split or adaptation |
| --- | --- | --- |
| `index.ts` | `Codemirror_ml_state` | Public package namespace |
| `text.ts` | `Text` | Text, logical lines, and cursors share one interface. Long logical lines use a private rope of bounded UTF-16 chunks. |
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
| Supplemental | UTF-16 surrogates and sharing, mapping, and config composition | 5/5 | 5/5 |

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

The shared state engine uses an injectable float millisecond clock and
defaults to zero. Callers can pass `wall_clock_ms` from the native or Melange
adapter to use wall-clock time. Arbitrary boxed values use OCaml identity as
the default facet and field comparison, so callers that need value comparison
supply it explicitly. Language data names are generative typed keys. JSON
values use the OCaml `Json` tree with lossless UTF-16 strings. Out-of-order
RangeSet builder inputs are rejected according to the documented sorted input
contract. RangeSet updates and mapping spills can still visit many layers
when ranges overlap heavily.

### Unicode primitives

| Upstream | Released behavior covered | Native | Melange (Node) |
| --- | --- | --- | --- |
| `@marijn/find-cluster-break` `1.0.4` ([`098961685c964055851434a40cbffb815057cc06`](https://code.haverbeke.berlin/marijn/find-cluster-break/commit/098961685c964055851434a40cbffb815057cc06)) | `test/test-cluster.js` → `test/unicode/test_unicode.ml`, 5/5 cases. Additional cases cover backward and interior offsets, optional extenders, isolated surrogates and table boundaries. | Pass | Pass |
| `@codemirror/state` `6.7.6` | `src/char.ts` code-point helpers and `src/column.ts`. The release has no direct tests for these helpers. Supplemental cases cover surrogate halves and pairing, whole clusters, tab overshoot, strict misses and the difference in tab advancement between counting and finding. | Pass | Pass |

The portable UTF-16 API uses `None` for an absent code point or a strict
column miss (upstream `NaN` and `-1`, respectively). Columns take positive
integer tab sizes and integer coordinates. UTF-8 conversion reports malformed
data and preserves arbitrary UTF-16 via the separate code-unit codec.

## Typed identity spike

| Upstream source module | OCaml spike module | Identity coverage |
| --- | --- | --- |
| [`state/src/transaction.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/transaction.ts) | `Codemirror_ml_state_typed_key.Transaction` | State effect and annotation types |
| [`state/src/facet.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/facet.ts) | `Codemirror_ml_state_typed_key.Facet` | Facet output, state field and compartment types |
| [`view/src/extension.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/src/extension.ts) | `Codemirror_ml_view_typed_key.Extension` | View plugin definition identity and instance value type |

The spike extracts a shared OCaml `Codemirror_ml_typed_key` primitive used by
both packages. Upstream relies on JavaScript identities. The OCaml primitive
provides a type-equality witness so each source module can recover its own
heterogeneous values without a cast. The State and View libraries can absorb
their corresponding modules as the full port lands.

The State port owns facet input and output capabilities and extension ordering.
The View port owns per-editor plugin lookup and lifecycle in `Editorview`.
Coverage consists of one shared positive identity and typed-recovery suite
covering six families and five compile-fail fixtures on both Native OCaml and
Melange. Upstream conformance cases ported by this spike: zero.
