# Implementation Plan

This plan operationalizes `docs/specification.md` and the detailed inventories in `docs/research/`. It is a coordination contract for parallel Devin child sessions.

## 1. Integration model

- Integration branch: `devin/codemirror-port-integration`.
- Each child works in a narrow ownership area on its own branch.
- Children push branches but do not open or merge pull requests unless explicitly reassigned.
- The coordinator integrates branches, resolves conflicts, and opens the consolidated pull request.
- A branch must report exact verification commands, passing tests, unported upstream tests, and intentional divergences.
- No test may be weakened or deleted to hide a behavioral mismatch.

## 2. Package ownership

| Workstream | Ownership boundary | Depends on | Initial evidence |
| --- | --- | --- | --- |
| Project scaffold | Root Dune/opam/README/license/CI/test harness layout | specification | Native and Melange smoke builds |
| Oracle ledger | `tooling/oracle`, `test/oracle` manifests | pinned upstream lock | Machine-readable inventory of all upstream cases |
| Unicode primitives | `src/unicode` | none | UTF-16/lone-surrogate/codepoint/grapheme tests |
| Regex compatibility | `src/regex` | Unicode primitives eventually | Differential regex fixtures |
| State core | `packages/state`, `test/upstream/state` | Unicode primitives eventually | 172 upstream state cases |
| Lezer common | `src/lezer/common` | none | 34 upstream common cases |
| Lezer LR/highlight | `src/lezer/lr`, `src/lezer/highlight` | Lezer common | generator/LR/highlight suites |
| Language core | `packages/language` | state core, Lezer | 13 upstream language cases plus integration fixtures |
| View model | `packages/view` | state core | display-free heightmap and semantic view tests |
| Melange adapter | `platform/melange` | view model | browser/DOM parity tests |
| Native adapter | `platform/native` | view model | fake-host and real-host tests |
| Commands/history | `packages/commands` | state core, view model command boundary | 200 upstream command runtime cases |
| Search | `packages/search` | state core, regex | 49 upstream search runtime cases |
| Autocomplete | `packages/autocomplete` | state core, view model | upstream autocomplete cases plus state-machine fixtures |
| Lint | `packages/lint` | state core, view model | upstream lint cases |
| Collab | `packages/collab` | state core | 24 upstream collab cases |
| Merge | `packages/merge` | state core, language later | 31 upstream merge cases |
| LSP client | `packages/lsp-client` | state core, feature packages | upstream LSP cases plus fake-server fixtures |
| Streamparser/legacy modes | Out of scope for product support; existing reference code must not block modern work | none | No new legacy investment |
| Language packages | `packages/lang-*` | language core, Lezer grammars | per-language upstream tests and parser goldens |
| Preset/themes | `packages/codemirror` | feature packages | setup composition/order tests |
| Lettera-like shell | separate application layer after editor core | LUI integration | cross-platform end-to-end workflows |

Ownership can be subdivided further when a workstream becomes a bottleneck, but public `.mli` contracts remain coordinator-owned until stabilized.

## 3. Sequencing

### Wave 0 — completed or active

1. Specification and upstream research.
2. Project scaffold.
3. Oracle ledger.
4. Unicode primitives.
5. Regex compatibility spike.
6. Lezer common runtime.
7. State core vertical slice.

### Wave 1 — after state core interfaces compile

1. Finish all state core tests and property/differential harnesses.
2. Port view-model heightmap, decorations, viewport/update state machines.
3. Port commands/history.
4. Port search on the regex interface.
5. Port collab core.
6. Port merge diff/chunk core.
7. Begin Lezer LR and highlight.

### Wave 2 — after view model and language contracts compile

1. Melange DOM adapter.
2. Native renderer/input adapter interfaces and fake host.
3. Language core.
4. Autocomplete, lint, merge UI state machines.
5. LSP client codecs and state machines.
6. Do not invest in streamparser-hosted legacy modes; they are out of scope.

### Wave 3 — full feature surface

1. Official language packages and grammars.
2. Language-data registry.
3. Basic setup/minimal setup and One Dark.
4. Browser test suite in Chromium, Firefox, and WebKit.
5. Native host test suite on each declared platform.
6. Performance benchmarks and release hardening.

### Wave 4 — Lettera-like shell

Start only after the editor vertical slice is real. Build a simple Lettera-like experience, not an Obsidian clone, using LUI and codemirror-ml. Bear and Lettera research informs UX; proprietary assets and behavior are not copied.

## 4. Shared contracts

The following invariants are mandatory across all workstreams:

- Mirror upstream CodeMirror implementation modularization package by package and source module by source module where feasible. OCaml module names should make the upstream correspondence obvious; any justified merge/split is documented in the parity matrix.
- Editor offsets are zero-based UTF-16 code-unit positions.
- Lines are one-based.
- Lone surrogates must not be silently lost.
- Ranges are half-open unless an upstream behavior explicitly says otherwise.
- Extension ordering, facet resolution, transaction ordering, and effect mapping are observable behavior.
- Backend-neutral logic must not import DOM, browser JavaScript, Unix UI APIs, or LUI.
- Melange-specific and native-specific behavior belongs behind adapter interfaces.
- Shared test fixtures must encode strings losslessly, including isolated surrogates.
- Persistent structures, incremental computation, precise cache invalidation, and bounded allocation are mandatory. Large-document behavior must avoid accidental quadratic algorithms and whole-document copies for localized edits.

## 5. Branch integration rules

Children should avoid editing these coordinator-owned files unless their assignment explicitly says otherwise:

- `docs/specification.md`
- `docs/implementation-plan.md`
- root `dune-project` and root opam files
- `test/oracle/codemirror-upstream-case-ledger.csv`

If a missing scaffold prevents local verification, a child may create the minimum build files needed on its branch, but must mark those files as integration candidates. The coordinator chooses the canonical scaffold.

## 6. Definition of done for a workstream

A workstream is done only when it has:

1. typed public `.mli` contracts;
2. implementation compiling with zero warnings in every applicable mode;
3. direct ports of all meaningful upstream tests in scope;
4. supplemental edge-case/property tests for behavior upstream leaves under-tested;
5. native verification;
6. Melange compile/runtime verification where applicable;
7. an updated parity matrix row with exact counts and omissions;
8. no undocumented TODO-level behavioral gaps.

## 7. Current status

- Specification and research reports are committed.
- Upstream case ledger and npm lock evidence are committed under `test/oracle/`.
- Scaffold, state core, Unicode, regex, Lezer common, and oracle tooling are active child workstreams.
- No implementation parity is claimed yet.
