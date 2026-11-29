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

The initial scaffold contains native and Melange smoke tests. The view input
mapping below covers the shared input primitives.

For each port, record the upstream tests and their corresponding OCaml tests,
with the verification status on both platforms. Record the upstream package
and TypeScript module paths alongside their OCaml counterparts, with the
reason for any module merge or split. Record any approved omission
with the upstream test file and name, the reason, the equivalent invariant
covered, and the approval reference.

### View input primitives

The shared modules are in `codemirror-ml.view` and exported by
`Codemirror_ml_view`. The source comparisons used
[view HEAD 8a90c7f](https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8)
and the release revisions above. The differences in the inspected view input
files between HEAD and the release affect Android selection handling, which
still needs a host implementation.

| Upstream module | Shared OCaml module | Responsibility |
| --- | --- | --- |
| `src/keymap.ts` | `Keymap` | Typed shortcuts, platform variants, scopes, precedence, catch-alls, chord state, and event effects. The host supplies normalized keys and the ordered facet bindings. |
| `src/input.ts` composition and `src/domobserver.ts` notifications | `Input` | Composition lifecycle, timing directives and key suppression, and composition history tags. The reducer takes notifications from both source modules so the adapter can own flush scheduling. |
| `src/domchange.ts` | `Domchange` | UTF-16 region diff, selection replacement detection, atomic cursor placement, and composition edit proposals. |
| `src/input.ts` mouse and touch handlers, with selection rules from `state/src/selection.ts` | `Pointer` | Default click and drag selection, modifiers, drag arbitration, touch suppression, and scroll intent. This part of `input.ts` is split out because it takes geometry and position mapping rather than mutation observations. The local selection representation is temporary while the state transaction API is integrated. |
| `src/input.ts` clipboard and drag/drop handlers | `Clipboard` | Copy and cut plans, paste and drop distribution, and linewise transfer policy. This part of `input.ts` is split out so the caller can supply a live snapshot across asynchronous clipboard or file operations. |

#### Test mapping

All 31 display-free fixture groups under
[`test/upstream/view_input`](../test/upstream/view_input) pass in native OCaml
and under Melange on Node. Browser fixture references below identify the
assertions adapted into the shared suites.

| OCaml suite | Groups | Upstream coverage |
| --- | ---: | --- |
| `input_keymap_test` | 6 | Derived from `src/keymap.ts`: grammar and platforms, scopes and precedence, catch-all identity and cancellation, character and layout fallback, modifier quirks, chord timing and prefix conflicts. Three catch-all and layout traces were also executed directly against the pinned TypeScript. |
| `input_composition_test` | 8 | Adapted from `webtest-domchange.ts`: ambiguous backspace, selection replaced by its prefix or suffix, either with additional text, or with new text sharing both ends. Adapted from `webtest-composition.ts`: rapid successive compositions, secondary cursors, edits before the cursor, and suppression when cursors share one composing node. Additional source-derived cases cover lone surrogates, Safari and Android timing, multiline start, read-only input and atomic insertion. |
| `input_pointer_test` | 9 | The four `state/test/test-selection.ts` cases for the primary range, sorting and merging, adjacent cursors, and merge direction share one fixture group. Eight gesture groups derive from `src/input.ts` and cover click, word and visual-line selection, extension and multiple ranges, drag arbitration, touch suppression, remapping and atomic adjustment, and scroll intent. |
| `input_clipboard_test` | 8 | Derived from `src/input.ts`: cross-editor linewise copy and paste, same-start insertion and deletion, clipboard marker lifecycle, linewise cut and custom separators, paste payload/UTF-16 handling, drag source, drop mapping, and delayed file results. |

Development comparisons against the pinned TypeScript also covered 132,374
short `findDiff` inputs and 200,640 normalized replacement inputs. The
committed tests exercise representative cases from those comparisons.

#### Integration

Create one keymap context per host environment and one identity per editor.
Reuse compiled maps until the effective binding sequence or platform changes.
The typed shortcut parser rejects empty segments. Map command IDs to stable
callback identities and use `prevent_default` for the upstream
`runScopeHandlers` return value.

Supply localized UTF-16 reads, host clocks, selection and composition spans,
hit tests, word and line bounds, and resolved atom policy. Apply edit and
selection proposals through state transaction mapping with their user event
and scroll metadata. Verify history grouping after the history extension is
wired. Browser selection and mutation observation, focus and scroll effects,
EditContext and platform clipboard transports, Android selection handles,
and real native and browser IME paths still require adapter coverage.

#### Native throughput and allocation

Run `opam exec -- dune exec bench/view_input/view_input_bench.exe`. The
benchmark preconstructs input snapshots and reports one operation or complete
chord per measurement. These sample results use arm64 macOS and OCaml 5.5.0.

| Workload | Operations/s | Allocated bytes/op |
| --- | ---: | ---: |
| Diff 64 UTF-16 units | 3,257,649 | 88 |
| Diff 4,096 UTF-16 units | 53,864 | 88 |
| Detect edit in 64 UTF-16 units | 3,079,767 | 280 |
| Detect edit in 4,096 UTF-16 units | 54,486 | 280 |
| Composition edit, 4 ranges | 9,513,051 | 760 |
| Composition edit, 32 ranges | 1,339,982 | 5,912 |
| Compile 256 bindings | 15,641 | 285,464 |
| Compile 512 bindings | 6,527 | 611,464 |
| Dispatch one key | 24,912,711 | 688 |
| Dispatch a 65-stroke chord | 142,457 | 46,256 |

Diff cost scales with the observed region and copies only the detected
insertion. The composition benchmark checks that every document read is one
UTF-16 unit in a virtual four-million-unit document. The compiled keymap
shares prefixes and keeps one catch-all list per scope. Pending chords retain
a compiled prefix node and replay their path when the compiled map changes.
These measurements cover the shared native primitives. Host text extraction
and JavaScript allocation are outside the benchmark.
