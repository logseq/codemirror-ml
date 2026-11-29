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

The initial scaffold contains native and Melange smoke tests. No upstream
case mapping has been recorded here.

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

## `lsp-client` foundations

The Dune library is `codemirror-ml.lsp_client` in `packages/lsp-client`.

| Upstream source | OCaml module | Scope |
| --- | --- | --- |
| `src/client.ts` | `Client`, `Json_rpc`, `Protocol` | The lifecycle, notification routing, sync policy, and workspace mappings stay in `Client`. The envelopes and typed LSP descriptors are split out so they can be reused and validated independently of any runtime or editor. |
| `src/workspace.ts` | `Workspace` | File registry, versions, synchronized snapshots, and staged changes. View selection, dispatch, and opening files through host UI are pending. |
| `src/pos.ts` | `Pos` | UTF-16 position conversions over an editor-supplied document index. `Pos.Snapshot` is a standalone line index for callers without an editor document. |
| `src/index.ts` | `Codemirror_ml_lsp_client` | Dune's package namespace exposes the modules available in this slice. |
| `src/plugin.ts`, `src/text.ts`, `src/theme.ts`, `src/completion.ts`, `src/definition.ts`, `src/diagnostics.ts`, `src/formatting.ts`, `src/hover.ts`, `src/references.ts`, `src/rename.ts`, `src/signature.ts` | Pending | These modules depend on the editor, feature, and view layers. |

The [upstream webtest file](https://code.haverbeke.berlin/codemirror/lsp-client/src/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed/test/webtest-client.ts)
is paired with the shared `test/lsp-client/lsp_cases.ml`. The upstream
`test/server.ts` fixture is adapted to a deterministic fake transport and clock.

| Upstream webtest lines | Cases | Native | Melange |
| --- | --- | --- | --- |
| 43, 48, 55, 64, 74, 83 | Connect, open, update, multiple changes, close, multiple files | Pass | Pass |
| 94, 109 | Mapping and mapping across syncs | Pass | Pass |
| 126, 136, 146, 164 | Invalid method, custom notification, unhandled notification, send exception | Pass | Pass |
| 195, 203 | Positions to and from LSP coordinates | Pass | Pass |
| 154, 179, 185, 210 | Editor messages and errors, Markdown rendering and highlighting | Pending | Pending |
| 219, 234, 251 | Rename, rename across concurrent edits, formatting command | Pending | Pending |
| 261, 285, 301, 318, 343, 363 | Completions, snippets, additional edits and their mapping, hover, signature help | Pending | Pending |

Additional shared checks cover surrogate pairs and lone surrogates, the
incremental sync cutoff, request cancellation and timeouts, connection failure
and recovery, and JSON-RPC optional values. Pending cases remain requirements
for the editor integration.

Integration assumes immutable document and ChangeSet snapshots, an indexed
UTF-16 line API with normalized LF separators, and a continuous ChangeSet
history while mapping positions for an open URI. Adapters supply JSON text
serialization, string conversion (including lone-surrogate escapes), transport
framing, and a serialized scheduler. Negotiated server encodings are visible
through `Protocol.position_encoding`. Wire positions use UTF-16 as in 6.3.1.
Passing a request handle replaces upstream's parameter-object identity
for cancellation. The handle only sends a cancellation notification.

The OCaml JSON-RPC codec validates envelopes, including response payload
presence. The upstream fixture sometimes omits `result` when a handler returns
JavaScript `undefined`. The adapted fixture sends an explicit JSON `null`.
Transport errors are reported through typed outcomes and events. Disconnect
settles outstanding work, and failed request sends release their timers
immediately. Upstream 6.3.1 can leave these requests or initialization promises
pending and retains its transport reference after disconnect. The host still
needs to present `window/showMessage` in an active editor to complete that
upstream behavior. No real LSP server or production editor adapter is exercised
by this slice.

`dune build @lsp-perf @lsp-perf-melange` runs a localized edit, sync, and mapping
benchmark for 4 KiB and 1 MiB documents and a workspace with 1,024 open files.
The timed edit loop uses prebuilt, structurally shared snapshots and excludes
initial opening and wire serialization. Both targets check that each edit
emits a one-byte patch and never invokes whole-document serialization. Native
reports OCaml heap allocations per edit. Melange reports sampled V8 heap
allocations from the Node inspector in a separate pass.
