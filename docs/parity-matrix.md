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

For each port, record the upstream tests and their corresponding OCaml tests,
with the verification status on both platforms. Record the upstream package
and TypeScript module paths alongside their OCaml counterparts, with the
reason for any module merge or split. Record any approved omission
with the upstream test file and name, the reason, the equivalent invariant
covered, and the approval reference.

### Merge and Collab computation

| Upstream source | OCaml implementation | Integration boundary |
| --- | --- | --- |
| `@codemirror/merge/src/diff.ts` | [`Codemirror_merge.Diff`](../packages/merge/diff.mli) in `codemirror-ml.merge` | The public [`Utf16`](../packages/merge/utf16.mli) support module supplies immutable code units and constant-time slices. Private `Merge_word_char` supplies Unicode 17 Alphabetic and Number properties used by the upstream JavaScript regular expression. |
| `@codemirror/merge/src/chunk.ts` | [`Codemirror_merge.Chunk`](../packages/merge/chunk.mli) in `codemirror-ml.merge` | `Chunk.Make` takes a Text adapter and consumes ordered, disjoint ChangeDesc ranges. Line lookup uses UTF-16 positions and the previous chunks must describe the pre-edit documents. |
| `@codemirror/collab/src/collab.ts`, `rebaseUpdates` | [`Collab.Make`](../packages/collab/collab.mli) in `codemirror-ml.collab` | A typed operations module supplies ChangeSet, ChangeDesc and StateEffect mapping. The caller supplies the ordered authority suffix from the submission's base version and stable client IDs. |

| Upstream test file | OCaml test | Native OCaml | Melange/Node |
| --- | --- | ---: | ---: |
| `merge/test/test-diff.ts` | [`test_diff.ml`](../test/upstream/merge/test_diff.ml), 5 raw and 14 presentable registrations | 19/19 | 19/19 |
| `merge/test/test-chunk.ts` | [`test_chunk.ml`](../test/upstream/merge/test_chunk.ml), construction and both update directions | 12/12 | 12/12 |
| `collab/test/test-rebasing-collab.ts` | [Authority fixtures](../test/upstream/collab/README.md#authority-fixture-mapping), eight scripted cases and 100 seeded schedules grouped under the randomized case | 9/10 | 9/10 |
| `collab/test/test-collab.ts` | [Client fixture dependencies](../test/upstream/collab/README.md#client-fixture-dependencies) | 0/14 | 0/14 |

Each runtime also passes four supplemental cases covering lone surrogates,
diff budgets, overrides and effect mapping. The Chunk tests use an ASCII
fixture Text adapter. The authority tests use a test-only change algebra and
peer simulator. The production Text, ChangeDesc, ChangeSet and StateEffect
adapters need their own conformance runs when State is available. The rebasing
case `properly undoes rebased changes` requires editor transactions and
history. Client configuration, version and pending state, receive transactions,
annotations and shared effects remain to be ported. Merge split and unified
views, decorations, spacers, conflict controls and their UI testing also remain.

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
coordinates in the suffix when the document length changes. Document editing,
rope sharing and full UI invalidation will need separate integration checks.

On repeated seed matches, Diff builds a linear extension index for a seed
after direct extensions scan a full range's worth of units. The matching
order and first-occurrence tie rule are unchanged. With two distinct
endpoints around 32,000 matching spaces, this reduced a stress run of
the raw diff from seconds to milliseconds on both runtimes. The timeout
still follows the upstream checkpoints and is a best-effort budget.
