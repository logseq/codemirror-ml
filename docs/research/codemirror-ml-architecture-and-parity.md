# CodeMirror 6 OCaml architecture and parity specification

## 1. Scope and acceptance

Implement one OCaml editor engine built for native OCaml and Melange. Both share the document, state, transactions, extension configuration, product feature algorithms and editor policies. The Melange adapter implements the web DOM contract. The native adapter draws a retained editor and owns OS text services, shaping, clipboard and accessibility integration.

Use the CodeMirror 6 development manifest as the package inventory. It lists 12 core and 24 additional packages, including `language-data`, `lsp-client`, `merge`, all official language modules, `legacy-modes` and One Dark. The npm package named `codemirror` is built from `codemirror/basic-setup` and supplies `basicSetup` and `minimalSetup`. The GitHub repository named `codemirror/codemirror` resolved to CodeMirror 5. The CM6 port includes its official legacy stream modes and the transitive semantics that features depend on, including Lezer. A CM5 API compatibility layer or arbitrary third-party JavaScript extension compatibility would be a separate scope decision. [Development manifest][dev] · [Setup][setup] · [Migration guide][migration]

| Surface | Required parity |
| --- | --- |
| Portable | Exact document, selections including metadata and main selection, mappings, serialized values, shared feature results, extension identity, callback and transaction traces, and observable error semantics for upstream JS, native OCaml and Melange. Document the idiomatic OCaml correspondence for each upstream API. |
| Melange | Preserve public DOM, CSS, event and focus contracts, scrolling, keyboard/clipboard behavior, composition, geometry, widget lifecycle and browser-measurement ordering. Compare on matched browser, fixture, scale, font and timing configuration. |
| Native | Exact shared state/interaction semantics and a supported native counterpart for each official editor capability, including widget placement, input, keyboard behavior, overlay/focus and accessibility. OS IME, fonts, clipping, clipboard transport and accessibility APIs require a reviewed equivalence contract. Public DOM handles, browser events and raw CSS live in the Melange API. Match exact portable invariants and qualify each native equivalent in its real host. |
| Publishable scope | Every public export, named feature/default, official grammar/dialect and legacy mode export has traceable and passing evidence on its applicable target. Missing evidence blocks the applicable claim. |

Before implementation, freeze a coherent source and dependency lock. Record exact upstream package versions, source revisions, npm integrity hashes, transitive dependencies, build tools, test corpus, Unicode data and runner/browser versions. Validate that the oracle builds, executes and discovers every eligible case. The individual snapshots at the end of this report are discovery evidence. Published packages from the isolated probes are separate evidence.

Name the first shipping native host and the full target matrix. macOS is a reasonable first Logseq integration target. Linux, Windows, iOS and Android require their own qualification when claimed. A system WebView can host an oracle or browser integration. A native parity result requires the native renderer, editor input and host text services.

## 2. Verified local precedents

| Precedent | Port decision |
| --- | --- |
| DataScript has a multi-mode Dune virtual `platform` module with native, Melange and js_of_ocaml implementations. Its signature semantics cover time, regex, storage and caching. Frontends have separate opam dependencies. [Dune core][ds-core] · [Platform signature][ds-platform] · [Package declarations][ds-project] | Reuse explicit dependency boundaries. A Dune virtual library fits a process-wide implementation chosen at link time. For view services use per-instance typed host injection, which permits multiple hosts, test clocks and deterministic test adapters. |
| DataScript CI verifies a pinned upstream build. Its differential script compares upstream JS with the native runner, with a separate Melange Node smoke lane. It maintains an upstream case alias table. [Test rules][ds-tests] · [Differential driver][ds-diff] · [Aliases][ds-alias] · [CI][ds-ci] | Extend the pattern to three-way differential and pair actual browser events separately. Match exact per-case semantics and fail on missing oracle artifacts, unmapped or stale cases and unexpected skips. |
| LUI builds one core in bytecode, native and Melange modes, with a Melange DOM adapter and installed assets. The main opam package includes web and native dependencies. Its native JSON library is a separate Dune stanza. [Core][lui-core] · [DOM][lui-dom] · [Package][lui-project] · [Assets][lui-assets] | Reuse the shared source and explicit adapter mode split. Use wrapped public libraries and adapter packages that isolate host dependencies. |
| LUI provides a controllable clock, display-free IME state machine, shaping/offset/caret APIs and an accessibility model. CI has OCaml, Web, Apple, Android and bridge lanes. [Clock][lui-clock] · [IME][lui-ime] · [Text and caret][lui-text] · [Accessibility][lui-a11y] · [CI][lui-ci] | Use fake clocks and testable adapter routines alongside OS suites. Evaluate LUI as a concrete host, with the editor retaining authority for its own text, input policy, selections, transaction history and viewport. Verify the shaping, input, accessibility and scroll contracts against real editor scenarios before choosing it. |

Keep compiler warnings enabled. Use documented public `.mli` interfaces, eliminate unchecked representation casts and avoid repeated list concatenation in hot paths. Protect native and JavaScript FFI with typed narrow interfaces plus integration tests.

## 3. Dune, opam and dependencies

| Proposed package | Library surface | Build modes |
| --- | --- | --- |
| `codemirror-ml` | Wrapped `Codemirror_ml` with offsets, immutable text, changes, selections, range sets, state, extension/configuration and transactions. | Bytecode, native, Melange |
| `codemirror-ml-editor` | Shared view runtime, command and keymap contracts, rendering plans, plugins, decorations, layout/viewport model and host signatures. | All three |
| `codemirror-ml-language` | Lezer-compatible parser/tree and highlighting runtime, and language data, indentation, folding, bracket and stream tooling. Keep grammar table compilation in a separate build tool. | Portable runtime in all three |
| `codemirror-ml-extensions` | Independently linkable modules for commands/history, search, autocomplete, lint, collab, merge, LSP, setup presets and themes. | All three |
| `codemirror-ml-languages` | Official grammar modules, legacy modes and registry. Permit subsets to be linked. | All three |
| `codemirror-ml-melange` | Browser renderer, DOM bindings, DOM extensions and CSS/assets. | Melange |
| `codemirror-ml-native` | Editor renderer, native text/input/clipboard/a11y contracts and an initial concrete host. Put optional LUI or additional native system bindings in host packages. | Native and bytecode where host permits |

Core never depends on a feature or platform. Editor, then language and features build on those contracts. Catalogs, adapters and application setup consume the relevant public libraries. Keep DOM classes, C stubs, JS promises and `Unix` out of the shared API. Use `(modes byte native melange)` for portable Dune libraries, `(using melange 0.1)` and `melange.emit` for emitted fixtures/consumers. Generate opam manifests from `dune-project`. The common dual-mode package may require the Melange compiler to install Melange artifacts, as DataScript does. Verify isolated native development installs before promising a compiler-free dependency closure. Verify that native programs have no Node/browser runtime dependency and browser consumers need no native host libraries. [Dune Melange guide][dune]

Test per-package `dune build -p`, native and browser consumer builds from clean switches outside the source workspace, dual consumption in one switch, documented compiler lower bounds and installed assets. The observed research toolchain is OCaml 5.5.0, Dune 3.24.2 and Melange 7.0.1-55. The proposed build graph remains to be verified. Preserve source notices and license texts for translated code, copied fixtures and generated tables, with explicit provenance. [CodeMirror license][cm-license] · [Lezer license][lezer-license]

## 4. Text, changes and transactions

### Text and ranges

- Use **UTF-16 code units** for every editor-facing text offset. Lines are one-based. A logical line break counts as one offset even when serialized as CRLF. Provide distinct document offsets, byte offsets, line numbers and screen/view units. Document half-open ranges, affinity, old/new document coordinates and LSP conversion. Check bounds with the owning document. Establish and test the common portable integer range before exposing maximum-length promises.
- Store immutable `Text.t` in a persistent balanced line/rope tree with cached UTF-16 lengths and line counts, bounded leaf chunks, efficient cursors and path-copying split/join. Reuse untouched subtrees. Design explicitly for a single very long line, empty trailing lines and unrecognized newline characters within a logical line under a custom split configuration.
- Use a lossless code-unit sequence. Prototype packed two-byte leaves and canonical WTF-8 with local indexing, and measure both. Preserve interior surrogate splits, lone surrogates and lossless rejoining so native cannot rely on a scalar-only UTF-8 representation. Offer a checked UTF-8 boundary for normal native callers and a lossless code-unit codec. Convert native shaping offsets with checkpointed UTF-16↔byte maps. Any replacement glyph for malformed Unicode stays in the presentation layer and must preserve a map back to the original text.
- Interpret default string input with LF, CRLF or CR split and LF output. Configured separators split only on literal matches and define state joining. The standalone Text line, slice and serialization contracts are distinct. The published JS oracle confirmed length six and line two at five for `["A😀B", "x"]`, both original surrogate halves available in slices, default line normalization, and custom CRLF counting once plus preservation of an unrecognized LF. [Position rules][state-doc] · [Persistent Text][text] · [State rules][state]
- Separate `Change_desc` and `Change_set`. Keep canonical changed/unchanged runs and inserted ropes. Match apply/invert/compose/map/filter, track deletion and tie-breaking, and maintain ordered before/after affinity. Range sets require persistent incremental mapping, point precedence, bias, sorted builder behavior and comparisons across sets. Keep normalized selections with anchor, head, main range, association, bidi level and vertical goal where upstream preserves them. [Change algebra][change] · [Selections][selection] · [Range sets][rangeset]

### Transaction processing

For each non-sequential spec, its changes refer to the transaction’s start document. A sequential spec’s changes refer to the previous result. Its selection and position-bearing effect coordinates are in the document produced by the spec’s changes, and must be remapped through the rest of the batch. Match later explicit selection precedence and ordered effects/annotations, and preserve lazy new state, document and selection behavior.

Resolve specs, process change filters and protected ranges with back-mapping, then apply transaction filters in upstream order and run extenders with exact bypass/replacement semantics. `filter=false` still allows extenders. Replacement specs re-enter with filtering disabled. Record ordered callback traces for re-entrancy, lazy reads and reconfiguration. Read transaction-phase facets from the correct snapshot, including allow-multiple-selections in the start state during reconfiguration. Separate command-level read-only behavior from editor-host editability. [Transactions][transaction] · [State application][state]

## 5. Typed extensions and public interfaces

An abstract `Extension.t` privately represents groups, precedence wrappers, existential facet providers and fields, and compartment placements. Use the five precedence buckets, stable encounter order, identity-based deduplication/promotion, correct provided-extension priority, and upstream semantics for duplicate compartment placement and reconfiguration. Two distinct providers with equal values remain distinct. A published oracle assertion verified the highest-precedence occurrence of an identical provider wins while independently constructed equal providers remain present. [Facet flattening][facet]

Use a private generative extensible GADT stamp and a rank-2 equality witness. A locally generated constructor matches only the corresponding typed witness and yields `Refl`. Store heterogeneous values existentially. A dense slot index or hash selects the candidate, and witness checking guards typed recovery. Avoid `Obj.magic`. Test identity generation and existential recovery in both compilers, including initialization, reconfiguration and native runtime concurrency assumptions. Give a mounted editor and its mutable registries one owner. Transfer revision-tagged data across asynchronous boundaries.

Illustrative API vocabulary. Mutually recursive state and transaction definitions can share one narrow implementation unit.

```ocaml
type ('a, 'b) eq = Refl : ('a, 'a) eq
type 'a key
val equal_key : 'a key -> 'b key -> ('a, 'b) eq option

type extension
type state
type transaction
type ('input, 'output) facet
type 'a facet_reader
type 'a field
type 'a effect_type
type effect = Effect : 'a effect_type * 'a -> effect
type 'a annotation_type
type annotation = Annotation : 'a annotation_type * 'a -> annotation
type compartment

val facet_reader : ('i, 'o) facet -> 'o facet_reader
val provide : ('i, 'o) facet -> 'i -> extension
val read : state -> 'o facet_reader -> 'o
val get_field : state -> 'a field -> 'a option
val make_effect : 'a effect_type -> 'a -> effect
val project_effect : 'a effect_type -> effect -> 'a option
val compartment_of : compartment -> extension -> extension
val reconfigure : compartment -> extension -> effect
```

- **Facets.** Match input/output types independently, default and static inputs, computed one/many inputs, dependencies on doc/selection/field/facet, read-only reader handles and enabled extensions. Match provider and output comparator behavior, slot cycle detection, invalidation and reuse during reconfiguration.
- **Fields.** Separate typed create/update, compare, dependent provisions, initialization overrides and opt-in JSON serialization. Document callback state snapshots, required/optional reads and behavior when removing or reinserting definitions.
- **Effects and annotations.** Model effect mapping through `Change_desc` and optional drop. Keep annotations separately typed with metadata retrieval and ordered behavior. Use ordinary effects for built-in configuration and compartment operations. Plugin lookup uses the same typed witness strategy.
- **View extensions.** Adapters publish typed facets for host-specific hooks so compartments can reconfigure them. Portable plugins receive shared editor handles, immutable updates and scoped resources. Portable widgets describe semantics and lifecycle. Frontend APIs receive abstract typed host DOM/event/measure handles for host-specific widgets, preserving equality, realization, update, destruction, coordinate and event-filtering behavior. [Facets and fields][facet] · [Effects][transaction] · [View extension lifecycle][view-ext] · [Widgets][widget]

Expose public `.mli` files that specify argument units, coordinate versions, ownership/lifetime, equality and callback order, validation, failure and cancellation, resource cost and platform applicability. Hide storage and configuration representations. Use `option` for optional reads, `result` for recoverable errors and documented exceptions where appropriate for programmer errors. Map every upstream observable error to an OCaml behavior. Add negative type-check tests for key, effect, offset and host-handle misuse.

## 6. View engine and hosts

**Shared engine.** Own dispatch, state revision checking, command/key priority, plugin lifecycle, decoration and selection plans, incremental viewport/height indexes, update/listener ordering, accessibility semantics, overlay policy and keyed measurements. Keep mutable caches and plugins local to the editor instance. Implement distinct measure/read and draw/write phases and preserve upstream restrictions on dispatch during updates and error delivery. Unsubscribe, cancel async work and destroy plugins and widgets on disposal. Reject or discard stale results as the upstream-facing contract requires. [Editor view][editor-view] · [Height map][heightmap] · [View lifecycle][view-ext]

**Host ports.** Inject narrow typed interfaces for root/widget/measurement handles, frame geometry, layout/hit-testing, retained rendering, focus, capture, system clipboard and IME, appearance, accessibility and scheduling. Typed events describe key, pointer, edit, composition, focus and scroll intent. Use a controllable monotonic clock, frame/idle queues and cancellation by generation/revision. Keep completion/diagnostic/LSP work outside the view update, reinserting results through typed dispatch with correct staleness and edit mapping. The display-free fake records ordered inputs, render plans, host effects and geometry replies.

**Melange DOM.** Preserve the editor, scroller, content and document/shadow-root APIs, publicly observed classes/attributes, contenteditable, ARIA/live announcements, CSS themes, mounting order and nonce. Implement DOM tiles and virtual gaps, selection synchronization, reparenting, owning window, bidirectional coordinate mapping, wrapping, viewport/scroll anchoring and widget lifecycle. Observe and reconcile DOM mutations, keyboard/pointer, clipboard, drag/drop, composition, EditContext and browser fallback paths. Preserve default-event cancellation, propagation order and actual browser editing behavior. Keep upstream JS in oracle workloads. [DOM observer][observer] · [Input][input] · [Editor view][editor-view]

**Native renderer.** Use a viewport-local retained height and width index and shaped runs. Support inline/block/replacement widgets, gutters, secondary selections, layers, dialogs, panels and tooltips. Shape with fallback fonts, tabs, ligatures, bidi/isolate data, wrapping and caret affinities. Preserve hit-testing, atomic ranges, logical and visual navigation, rectangular selection, vertical goal column and scroll anchors. Distinguish logical coordinates from UTF-8 shaping offsets and device pixels. LUI’s conversion from UTF-16 to UTF-8 byte offsets maps a surrogate’s second half to the same character start. Storage and renderer positions therefore need an explicit map. [LUI shaping and caret][lui-text] · [Upstream viewport][view-state]

**Native input and accessibility.** Integrate the native text service for committed and marked text, bounded surrounding text, replacement ranges, cursor and selection, candidate rect and focus. Distinguish marked display from observable transactions. CodeMirror exposes transactions during relevant composition sequences, so a commit-only native input policy requires source-specific proof. Guard against duplicated virtual-key, text, drag and accessibility edits. Support clipboard formats/multi-selection semantics, gestures and drag/drop, focus traversal through widgets, accessibility text/range queries and edits, and announcements. Qualify these on the declared real OS targets, including real IME and assistive technology. [LUI reducer][lui-ime] · [Accessibility][lui-a11y] · [Upstream composition tests][composition-tests]

## 7. Features, parsers and Unicode

- **Lezer** needs compatible tree and node props, cursors and buffers, persistent fragments and incremental reuse, mixed/overlaid trees, stop/resume, error recovery, LR stack semantics and external tokenizers/specializers. A pinned offline upstream compiler can emit audited portable artifacts. Handwritten runtime features, tokenizers and stream modes run under both targets. Include grammar generator cases if claiming its authoring API. Test exact trees, spans, mounts, parse recovery, owned highlighting ranges and indents across incremental edits. [Language runtime][language] · [Lezer fragments][lezer-common] · [LR runtime][lezer-lr] · [Markdown incremental tests][lezer-markdown]
- **Regex and Unicode** are release risks. Test ECMAScript flags, property escapes, case folding, lookaround, anchors, backreferences, capture metadata, multiline/zero-width progress and replacements. PCRE or `Str` does not establish equivalence. Evaluate a portable implementation or a narrow engine alternative with a pinned oracle and latency budget. Verify the Unicode and segmentation data required for NFKD, word classes, grapheme movement and bidi. JS probes showed `ﬀ` matched by `ff` maps to one original unit and empty regex matches over `😀` occur at offsets zero and two. [Search normalization][search-cursor] · [Regexp][regexp] · [Cluster algorithm][clusters]
- **Commands/history, search and completion** require keymap/command priority, multi-cursor and selection-only behavior, timed grouping, inverted effects, rebasing, exact result ordering, cancellation and stale results. **Lint, collab and merge** need diagnostic mapping and actions, OT version/rebase/echo/convergence, chunk/inline diffs, accept/revert commands and aligned spacers. Keep pure policies shared. [Commands][commands] · [Autocomplete][autocomplete] · [Lint][lint] · [Collab][collab] · [Merge][merge]
- **LSP and catalogs** require typed JSON-RPC codecs and injected transport, exact capabilities/workspace mapping and revision semantics, synchronization, request positions, cancellation, edits and presentation. Test with a deterministic fake server and a pinned real server. Verify preset keymap and extension order, each official language’s aliases, dialects, lazy load paths and exported modes. The inspected registry has 143 descriptions. The legacy source contains 103 JS mode files and 144 declared mode constants. [LSP][lsp] · [Presets][setup] · [Registry][registry] · [Legacy modes][legacy]

## 8. Testing and parity governance

The 36 manifest packages contain **35 `test-*.ts` files and 14 `webtest-*.ts` files** at their inspected revisions. This counts source files. The upstream runner discovers compiled `test-*.js` and `webtest-*.js`. Capture the actual case list and dynamic expansions via that runner. Separate Lezer and utility tests and their corpora from this count. [Runner][dev-runner] · [Test discovery][testtool]

| Area | Source inventory |
| --- | --- |
| State | Seven files covering changes, character categories, facets, ranges, selections, state and text. |
| View | One display-free height-map file and 11 browser files covering bidi, composition, coordinates, direction, DOM changes, decoration drawing/drawing, events, extension lifecycle, hover and motion. |
| Features | Commands has three Node files and one web file. Search has three Node files. Collab and merge have two Node files each. Lint has one Node file. Autocomplete and LSP each have one web file. |
| Language | Three Node files in Language. Thirteen Node files across Go, HTML, JavaScript, Jinja, Less, Liquid, Markdown, Python, SQL and XML. Several others and the default setup/catalog lack matching test files. |
| Dependencies | Additional Lezer tree, generator, grammar and mixed/incremental parser tests and fixture corpora. Cluster breaking and style utilities also have their own suites. |

1. **Per-case and per-feature manifests.** Key executable cases by package, fixed source identity, source path and full runner title with a stable duplicate discriminator. Store source hashes, fixtures, skips and generated-case provenance. Link cases to direct local ports or differential tests that assert equivalent outcomes. Give each browser case with a host-independent assertion a native counterpart. Inventory exports, features/defaults and language/mode entry points independently to catch upstream coverage gaps. Fail on unmapped or stale cases, undocumented skips and absent fixtures. Require reviewed dispositions for pre-existing upstream skips.
2. **Unit and properties.** Native Alcotest and emitted Melange/Node runners use the same portable assertions and fixtures. Use a deliberately simple code-unit reference for rope tests, compare incremental and clean computations and respect valid preconditions on change laws. Test affinity and malformed Unicode, dependency and cycle behavior, repeated compartment replacement and randomized convergence. Preserve seed, platform, minimized scenario and event mismatch. Validate negative OCaml type cases and declared codecs.
3. **Three-way differential.** Use a versioned, lossless JSONL operation protocol and checkpoint snapshots. Encode all strings as code units or an encoding preserving surrogates. Include document/selection state, position maps, extension/lifecycle traces, ordered effects/annotations, errors, syntax trees and user-facing feature data. Stub time, PRNG, network and task ordering. Canonicalize only proven unobservable data. Run fixed seeds for each change and long fuzz runs on schedule with durable regression fixtures.
4. **Real browser and native.** Run the pinned upstream browser suite and mapped assertions plus paired Playwright fixtures in Chromium, Firefox and WebKit. Record exact semantics and declared per-metric geometry tolerances under fixed fonts and viewport. Run the native host contract against display-free inputs and renderer snapshots, then real native windows for typing, visual cursor movement, wrapping/bidi, IME, clipboard, focus, drag/drop, overlays, accessibility, scale and teardown. Synthetic composition and fake hosts test reducer behavior. Device/browser text service and assistive technology qualification use real integration.
5. **Qualification.** Make package install tests, compiler warnings, API docs, per-case and feature inventories, all applicable runtime lanes and benchmarks release gates. A missing oracle, browser or declared native host must fail its required lane. Coverage percentage alone cannot establish parity. Review each upstream baseline bump for changed exports, tests, expected output and native mapping. Preserve fixture/package provenance and publish the exact tested compatibility matrix.

## 9. Performance and execution sequence

- **Text and indexing.** Require logarithmic seek by offset/line with bounded leaf lookup, path-copying splices plus work proportional to edited data, and no whole-document materialization for normal input. Track nodes copied, allocations, peak/retained history and conversion work.
- **State and view.** Keep work dependent on affected change runs, slots and visible layout. Map ranges with structural reuse. Virtualize viewport plus overscan and explicitly pinned regions, maintain logarithmic height lookup, keep measure/write phases and never routinely shape the full document on scroll or a local edit. Bound cache sizes and asynchronous queues and release resources on disposal.
- **Benchmarks.** Measure native and Melange separately with reproducible corpus sizes and host configuration. Include huge files and monolithic lines, dense decorations, bidi/wrap, multi-cursor, editing, scrolling, language switches, diff/merge, undo/rebase, cold start and destruction. Record p50/p95/p99 key-to-paint, memory, allocations, display-node touches and frame overruns. Start by measuring against a 16.7 ms frame at 60 Hz. Set numerical gates after calibration against pinned upstream and known hardware.
- **Spec and risk spikes first.** Freeze coherent oracle/support scope, manifest and interfaces before parallel implementation. Prove typed witness generation on both compilers, lossless rope/codec, ECMAScript regex options, package isolation, parser artifacts and host geometry/IME. Deliver a vertical slice from text → state → dispatch → real frontend input and recorded oracle comparison.
- **Parallel ownership after interfaces.** Assign separate children to text/change/selection, facets/state/transactions, shared editor/viewport, Melange DOM, native layout/input/a11y, Lezer/grammar tooling, official language clusters, legacy/catalog, commands/history, search/regex, autocomplete/lint, collab/merge, LSP and parity infrastructure. Split language clusters further once the parser contracts stabilize. Keep one owner for public signatures and shared fixtures, and one parity reviewer. Define each stream by exact interfaces, test/feature IDs and expected evidence.
- **Open decisions.** Lock a coherent upstream package set and test inventory. Choose the native target matrix and concrete hosts. Resolve lossless string storage and regex before public API freeze. Verify generated grammar tables, scheduler budgets and real native input. Establish working opam consumer builds and measured performance budgets before release.

## 10. Evidence and provenance

DataScript was inspected at `9f2e87f0498cd5bd5b7d2472642c6a91b863e238` and LUI at `7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c`. Their working trees remained clean. Source archives and released npm oracle artifacts were inspected in a scratch directory. Six isolated published-package assertions passed using `@codemirror/state@6.6.0` and `@codemirror/search@6.6.0`, with `codemirror@6.0.2` also installed. Zero-width regex offsets were observed as `[0, 2]`. Complete upstream suite execution and every port test remain implementation work. No repository was changed.

### Discovery revisions

The following are individually inspected or remotely resolved revisions. The listed Lezer grammar revisions resolved by lookup still need complete source and corpus qualification. Use this discovery provenance to assemble and qualify the final compatibility lock.

| Repository | Observed revision |
| --- | --- |
| `codemirror/autocomplete` | [`9a01794def6f9f12468805dce2d687b7548ff469`](https://github.com/codemirror/autocomplete/tree/9a01794def6f9f12468805dce2d687b7548ff469) |
| `codemirror/basic-setup` | [`b43b3ae8dd8986d1bff587113ea32ab365246217`](https://github.com/codemirror/basic-setup/tree/b43b3ae8dd8986d1bff587113ea32ab365246217) |
| `codemirror/collab` | [`886bed4e1c1d77e77a12bfc3004bf4d08d96cc85`](https://github.com/codemirror/collab/tree/886bed4e1c1d77e77a12bfc3004bf4d08d96cc85) |
| `codemirror/commands` | [`5b9bac974f2c4af3e20b045adef949667872ecad`](https://github.com/codemirror/commands/tree/5b9bac974f2c4af3e20b045adef949667872ecad) |
| `codemirror/dev` | [`c010426d06689a7115aa9df08425126b6d3ead2f`](https://github.com/codemirror/dev/tree/c010426d06689a7115aa9df08425126b6d3ead2f) |
| `codemirror/lang-angular` | [`ecc5038f078107c9c4ce454898101e0ab241b17b`](https://github.com/codemirror/lang-angular/tree/ecc5038f078107c9c4ce454898101e0ab241b17b) |
| `codemirror/lang-cpp` | [`998386061cd6489088af240bbf1e5a56ea1de217`](https://github.com/codemirror/lang-cpp/tree/998386061cd6489088af240bbf1e5a56ea1de217) |
| `codemirror/lang-css` | [`7b7835bdaf0ddd21f669c5db519a28279d438adf`](https://github.com/codemirror/lang-css/tree/7b7835bdaf0ddd21f669c5db519a28279d438adf) |
| `codemirror/lang-go` | [`9aa5fa23bf17995fe54ceb7a8bfd977d757bc982`](https://github.com/codemirror/lang-go/tree/9aa5fa23bf17995fe54ceb7a8bfd977d757bc982) |
| `codemirror/lang-html` | [`06eec80142b8d13f33f938cbd0c7f329e7ee69af`](https://github.com/codemirror/lang-html/tree/06eec80142b8d13f33f938cbd0c7f329e7ee69af) |
| `codemirror/lang-java` | [`95f97857be64afd44ef7d131a32c0a4d19ff1845`](https://github.com/codemirror/lang-java/tree/95f97857be64afd44ef7d131a32c0a4d19ff1845) |
| `codemirror/lang-javascript` | [`aac430a8d38669711cc2a4727fd6418b9634807d`](https://github.com/codemirror/lang-javascript/tree/aac430a8d38669711cc2a4727fd6418b9634807d) |
| `codemirror/lang-jinja` | [`ae2c2fd5b73137c444021ebfa99d40fffccb66d6`](https://github.com/codemirror/lang-jinja/tree/ae2c2fd5b73137c444021ebfa99d40fffccb66d6) |
| `codemirror/lang-json` | [`e6931edad7aad9fa31375848ca5a4c674eec4e99`](https://github.com/codemirror/lang-json/tree/e6931edad7aad9fa31375848ca5a4c674eec4e99) |
| `codemirror/lang-less` | [`1c96ffe057940c057924dc262520e6661a64bca9`](https://github.com/codemirror/lang-less/tree/1c96ffe057940c057924dc262520e6661a64bca9) |
| `codemirror/lang-lezer` | [`0c8db4dee3e02bbd244acf6e5d09b51eb300699a`](https://github.com/codemirror/lang-lezer/tree/0c8db4dee3e02bbd244acf6e5d09b51eb300699a) |
| `codemirror/lang-liquid` | [`2a6513dd51193badea8a44a0696f961162a68fa0`](https://github.com/codemirror/lang-liquid/tree/2a6513dd51193badea8a44a0696f961162a68fa0) |
| `codemirror/lang-markdown` | [`8f73fd5013a1aaa3d3319f9165fff3100d159124`](https://github.com/codemirror/lang-markdown/tree/8f73fd5013a1aaa3d3319f9165fff3100d159124) |
| `codemirror/lang-php` | [`0a77c14a3b8daacd84c8d1711730138b1b1182f5`](https://github.com/codemirror/lang-php/tree/0a77c14a3b8daacd84c8d1711730138b1b1182f5) |
| `codemirror/lang-python` | [`a3220f0eb8ef0eb4568e625f4cc92ad4665ccd3b`](https://github.com/codemirror/lang-python/tree/a3220f0eb8ef0eb4568e625f4cc92ad4665ccd3b) |
| `codemirror/lang-rust` | [`2cb26297150555992d5478418e9857433e3eaf90`](https://github.com/codemirror/lang-rust/tree/2cb26297150555992d5478418e9857433e3eaf90) |
| `codemirror/lang-sass` | [`2694541226eb84e3d65a7b98a6f7872a47600172`](https://github.com/codemirror/lang-sass/tree/2694541226eb84e3d65a7b98a6f7872a47600172) |
| `codemirror/lang-sql` | [`f5b0b0ba1811f87db2d1733f005585bd43322980`](https://github.com/codemirror/lang-sql/tree/f5b0b0ba1811f87db2d1733f005585bd43322980) |
| `codemirror/lang-vue` | [`11b4cd857adddd7133f0e999d1a841c276044895`](https://github.com/codemirror/lang-vue/tree/11b4cd857adddd7133f0e999d1a841c276044895) |
| `codemirror/lang-wast` | [`0bd921b5b3aaef5e4c92d075d0aa02799544ab2e`](https://github.com/codemirror/lang-wast/tree/0bd921b5b3aaef5e4c92d075d0aa02799544ab2e) |
| `codemirror/lang-xml` | [`485d9fd66c91dba75fdf0f23b21faf4eb83d070f`](https://github.com/codemirror/lang-xml/tree/485d9fd66c91dba75fdf0f23b21faf4eb83d070f) |
| `codemirror/lang-yaml` | [`22ed4ccb1a22107d14b60f15b4f82918a23ec75a`](https://github.com/codemirror/lang-yaml/tree/22ed4ccb1a22107d14b60f15b4f82918a23ec75a) |
| `codemirror/language` | [`8e9700018446d46f23267f6e31da56628d5117c0`](https://github.com/codemirror/language/tree/8e9700018446d46f23267f6e31da56628d5117c0) |
| `codemirror/language-data` | [`fb1e79a62f93b5f585d77b80f91f8c49b011b69b`](https://github.com/codemirror/language-data/tree/fb1e79a62f93b5f585d77b80f91f8c49b011b69b) |
| `codemirror/legacy-modes` | [`ca1becfc97b36d461f77cf631b95b80185fdfb3a`](https://github.com/codemirror/legacy-modes/tree/ca1becfc97b36d461f77cf631b95b80185fdfb3a) |
| `codemirror/lint` | [`a73629893c436da6e39fe9813ad2e2a5f7c98601`](https://github.com/codemirror/lint/tree/a73629893c436da6e39fe9813ad2e2a5f7c98601) |
| `codemirror/lsp-client` | [`97bb453eb772a6a1dbd70ccd3b68fd2b89de28cd`](https://github.com/codemirror/lsp-client/tree/97bb453eb772a6a1dbd70ccd3b68fd2b89de28cd) |
| `codemirror/merge` | [`3bc269331394691dcce9784ba8c93b318d15535f`](https://github.com/codemirror/merge/tree/3bc269331394691dcce9784ba8c93b318d15535f) |
| `codemirror/search` | [`4db1811530f9e77239e5de8bd7bb155ffc0377e0`](https://github.com/codemirror/search/tree/4db1811530f9e77239e5de8bd7bb155ffc0377e0) |
| `codemirror/state` | [`9c801279cb83011e6f92af778f4443406e8f1200`](https://github.com/codemirror/state/tree/9c801279cb83011e6f92af778f4443406e8f1200) |
| `codemirror/theme-one-dark` | [`93b5df3b510615d8add14b1cbe25158468cdd402`](https://github.com/codemirror/theme-one-dark/tree/93b5df3b510615d8add14b1cbe25158468cdd402) |
| `codemirror/view` | [`fbff59ba004d80d8c914f64c42586387b08706ac`](https://github.com/codemirror/view/tree/fbff59ba004d80d8c914f64c42586387b08706ac) |
| `codemirror/website` | [`84be9d74034d6db925b6834c9e39ab2b438c002c`](https://github.com/codemirror/website/tree/84be9d74034d6db925b6834c9e39ab2b438c002c) |
| `lezer-parser/common` | [`d87b56cbe3d6f54edb5b8343ee794f8f96f9c86c`](https://github.com/lezer-parser/common/tree/d87b56cbe3d6f54edb5b8343ee794f8f96f9c86c) |
| `lezer-parser/cpp` | [`e0dcfb11c17cd0b08cc49835a4b0ab536d5ac253`](https://github.com/lezer-parser/cpp/tree/e0dcfb11c17cd0b08cc49835a4b0ab536d5ac253) |
| `lezer-parser/css` | [`c39c02a5d6a3e0d34e4ba03960e90491b2697c1f`](https://github.com/lezer-parser/css/tree/c39c02a5d6a3e0d34e4ba03960e90491b2697c1f) |
| `lezer-parser/generator` | [`a9df8bd1d0a7d5eaa51916b539389b1747174b9d`](https://github.com/lezer-parser/generator/tree/a9df8bd1d0a7d5eaa51916b539389b1747174b9d) |
| `lezer-parser/go` | [`30902cd4b91acc171c3f051ed30353d7097bee9b`](https://github.com/lezer-parser/go/tree/30902cd4b91acc171c3f051ed30353d7097bee9b) |
| `lezer-parser/highlight` | [`8b4907f3cb5b258e056e13dded092550b3043836`](https://github.com/lezer-parser/highlight/tree/8b4907f3cb5b258e056e13dded092550b3043836) |
| `lezer-parser/html` | [`eb24c6afceb02eb09982684fbae975a3203745a2`](https://github.com/lezer-parser/html/tree/eb24c6afceb02eb09982684fbae975a3203745a2) |
| `lezer-parser/java` | [`2b8cdb3f3cd08372683ca316fb4d91f78775a8ea`](https://github.com/lezer-parser/java/tree/2b8cdb3f3cd08372683ca316fb4d91f78775a8ea) |
| `lezer-parser/javascript` | [`5575a6bf84ffc388c18b363e2ded91cf77c2c292`](https://github.com/lezer-parser/javascript/tree/5575a6bf84ffc388c18b363e2ded91cf77c2c292) |
| `lezer-parser/json` | [`acca28538e7792cb9d7298429944a62dfbefd17e`](https://github.com/lezer-parser/json/tree/acca28538e7792cb9d7298429944a62dfbefd17e) |
| `lezer-parser/lezer` | [`a4284ee6ef0d529a07161f3534c8ef1aaa8efc99`](https://github.com/lezer-parser/lezer/tree/a4284ee6ef0d529a07161f3534c8ef1aaa8efc99) |
| `lezer-parser/lr` | [`ed59b8b9c0c26164d6483f4c881a8c200184894e`](https://github.com/lezer-parser/lr/tree/ed59b8b9c0c26164d6483f4c881a8c200184894e) |
| `lezer-parser/markdown` | [`30fe1b12a53f58ebab66e156a7847484addf610b`](https://github.com/lezer-parser/markdown/tree/30fe1b12a53f58ebab66e156a7847484addf610b) |
| `lezer-parser/php` | [`0c3b915be54eadd97b6c0af55f82054c1706d7b8`](https://github.com/lezer-parser/php/tree/0c3b915be54eadd97b6c0af55f82054c1706d7b8) |
| `lezer-parser/python` | [`fce24bff34d8ec63c64bb005d2d0af854d75362f`](https://github.com/lezer-parser/python/tree/fce24bff34d8ec63c64bb005d2d0af854d75362f) |
| `lezer-parser/rust` | [`76384f5f51927b96bfd4025a6ef4f3483cefcdd9`](https://github.com/lezer-parser/rust/tree/76384f5f51927b96bfd4025a6ef4f3483cefcdd9) |
| `lezer-parser/sass` | [`28129d37753fa3a20f11af1cd415047d2adef690`](https://github.com/lezer-parser/sass/tree/28129d37753fa3a20f11af1cd415047d2adef690) |
| `lezer-parser/xml` | [`c4b5588921ddb1f64bf95d1203035cd0aa290796`](https://github.com/lezer-parser/xml/tree/c4b5588921ddb1f64bf95d1203035cd0aa290796) |
| `lezer-parser/yaml` | [`3134d141d2134282b243f0c386a3c7977f943153`](https://github.com/lezer-parser/yaml/tree/3134d141d2134282b243f0c386a3c7977f943153) |
| `logseq/datascript-ocaml` | [`9f2e87f0498cd5bd5b7d2472642c6a91b863e238`](https://github.com/logseq/datascript-ocaml/tree/9f2e87f0498cd5bd5b7d2472642c6a91b863e238) |
| `logseq/lui` | [`7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c`](https://github.com/logseq/lui/tree/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c) |
| `marijnh/crelt` | [`9d235d13ba1f0188e9d544da8c01afd3e00488da`](https://github.com/marijnh/crelt/tree/9d235d13ba1f0188e9d544da8c01afd3e00488da) |
| `marijnh/find-cluster-break` | [`8f34e1c3b65a1ce0e2222eb79c5308ec4b81ab73`](https://github.com/marijnh/find-cluster-break/tree/8f34e1c3b65a1ce0e2222eb79c5308ec4b81ab73) |
| `marijnh/style-mod` | [`b81da5faab1717c362e57749752a4f8084ff2201`](https://github.com/marijnh/style-mod/tree/b81da5faab1717c362e57749752a4f8084ff2201) |
| `marijnh/testtool` | [`0e90c28305966c5a62aee0b04ac010dd5e8afdb5`](https://github.com/marijnh/testtool/tree/0e90c28305966c5a62aee0b04ac010dd5e8afdb5) |
| `marijnh/w3c-keyname` | [`8c3c678f421d1c7fe8d1acd2d5f6c9368bd90865`](https://github.com/marijnh/w3c-keyname/tree/8c3c678f421d1c7fe8d1acd2d5f6c9368bd90865) |

[dev]: https://github.com/codemirror/dev/blob/c010426d06689a7115aa9df08425126b6d3ead2f/bin/packages.js#L3-L46
[dev-runner]: https://github.com/codemirror/dev/blob/c010426d06689a7115aa9df08425126b6d3ead2f/bin/cm.js#L348-L360
[setup]: https://github.com/codemirror/basic-setup/blob/b43b3ae8dd8986d1bff587113ea32ab365246217/src/codemirror.ts#L50-L94
[migration]: https://github.com/codemirror/website/blob/84be9d74034d6db925b6834c9e39ab2b438c002c/site/docs/migration/index.md
[testtool]: https://github.com/marijnh/testtool/blob/0e90c28305966c5a62aee0b04ac010dd5e8afdb5/src/testtool.js#L4-L42
[ds-core]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/impl/dune
[ds-platform]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/impl/platform.mli
[ds-project]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/dune-project
[ds-tests]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/test/dune#L205-L257
[ds-diff]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/script/cross_runtime_parity.sh#L65-L82
[ds-alias]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/test/upstream_test_aliases.tsv
[ds-ci]: https://github.com/logseq/datascript-ocaml/blob/9f2e87f0498cd5bd5b7d2472642c6a91b863e238/.github/workflows/ci.yml#L176-L203
[lui-core]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/src/dune
[lui-dom]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/web/melange/dune
[lui-project]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/dune-project
[lui-assets]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/web/src/dune
[lui-clock]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/src/lui_clock.mli
[lui-ime]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/native/lui_ime/lui_ime.mli
[lui-text]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/native/lui_text/lui_text.mli
[lui-a11y]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/native/lui_a11y/lui_a11y.mli
[lui-ci]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/.github/workflows/ci.yml
[state-doc]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/README.md
[text]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/text.ts
[state]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/state.ts
[change]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/change.ts
[selection]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/selection.ts
[rangeset]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/rangeset.ts
[facet]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/facet.ts
[transaction]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/src/transaction.ts
[cm-license]: https://github.com/codemirror/state/blob/9c801279cb83011e6f92af778f4443406e8f1200/LICENSE
[view-ext]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/extension.ts
[editor-view]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/editorview.ts
[widget]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/decoration.ts
[heightmap]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/heightmap.ts
[observer]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/domobserver.ts
[input]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/input.ts
[view-state]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/src/viewstate.ts
[composition-tests]: https://github.com/codemirror/view/blob/fbff59ba004d80d8c914f64c42586387b08706ac/test/webtest-composition.ts
[language]: https://github.com/codemirror/language/blob/8e9700018446d46f23267f6e31da56628d5117c0/src/language.ts
[lezer-common]: https://github.com/lezer-parser/common/blob/d87b56cbe3d6f54edb5b8343ee794f8f96f9c86c/src/parse.ts
[lezer-license]: https://github.com/lezer-parser/common/blob/d87b56cbe3d6f54edb5b8343ee794f8f96f9c86c/LICENSE
[lezer-lr]: https://github.com/lezer-parser/lr/blob/ed59b8b9c0c26164d6483f4c881a8c200184894e/src/parse.ts
[lezer-markdown]: https://github.com/lezer-parser/markdown/blob/30fe1b12a53f58ebab66e156a7847484addf610b/test/test-incremental.ts
[search-cursor]: https://github.com/codemirror/search/blob/4db1811530f9e77239e5de8bd7bb155ffc0377e0/src/cursor.ts
[regexp]: https://github.com/codemirror/search/blob/4db1811530f9e77239e5de8bd7bb155ffc0377e0/src/regexp.ts
[clusters]: https://github.com/marijnh/find-cluster-break/blob/8f34e1c3b65a1ce0e2222eb79c5308ec4b81ab73/src/index.js
[commands]: https://github.com/codemirror/commands/blob/5b9bac974f2c4af3e20b045adef949667872ecad/src/commands.ts
[autocomplete]: https://github.com/codemirror/autocomplete/blob/9a01794def6f9f12468805dce2d687b7548ff469/src/index.ts
[lint]: https://github.com/codemirror/lint/blob/a73629893c436da6e39fe9813ad2e2a5f7c98601/src/lint.ts
[collab]: https://github.com/codemirror/collab/blob/886bed4e1c1d77e77a12bfc3004bf4d08d96cc85/src/collab.ts
[merge]: https://github.com/codemirror/merge/blob/3bc269331394691dcce9784ba8c93b318d15535f/src/index.ts
[lsp]: https://github.com/codemirror/lsp-client/blob/97bb453eb772a6a1dbd70ccd3b68fd2b89de28cd/src/index.ts
[registry]: https://github.com/codemirror/language-data/blob/fb1e79a62f93b5f585d77b80f91f8c49b011b69b/src/language-data.ts
[legacy]: https://github.com/codemirror/legacy-modes/tree/ca1becfc97b36d461f77cf631b95b80185fdfb3a/mode
[dune]: https://github.com/ocaml/dune/blob/3.24.2/doc/melange.rst
