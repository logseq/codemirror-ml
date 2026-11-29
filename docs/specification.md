# codemirror-ml Specification

## 1. Purpose

`codemirror-ml` is a complete OCaml port of CodeMirror 6. It exists to provide a type-safe editor core and editor UI that can run both:

1. in JavaScript/WebAssembly-adjacent web environments through Melange, and
2. in native OCaml applications through a backend-neutral rendering/input abstraction, including LUI native hosts.

The port must use OCaml's type system and module system as a first-class design tool rather than mechanically imitate TypeScript's dynamic shapes. Invalid editor states should be unrepresentable where practical, while public behavior remains indistinguishable from upstream CodeMirror.

This is a clean OCaml implementation informed by the MIT-licensed upstream project. It must preserve the upstream copyright and license notices required by the MIT license.

## 2. User requirements

The binding requirements for this repository are:

- Port all CodeMirror functionality.
- Behavior must be exactly the same as upstream CodeMirror.
- All meaningful upstream tests must be covered by ported tests.
- Support both Melange and native targets.
- Write this specification before implementation, then implement and verify against it.
- Use OCaml type-system and ecosystem best practices.
- Maximize parallel Devin child sessions for implementation and verification.
- A later application shell may provide a simple Lettera-like editing experience using LUI and `codemirror-ml`; it is not an Obsidian clone.

## 3. Upstream baseline

The canonical upstream repositories have moved from GitHub to `https://code.haverbeke.berlin/codemirror/<name>`. The baseline is the canonical `main` HEAD shallow-cloned on 2026-11-29, not the stale GitHub mirror. Commit hashes are abbreviated here but must be recorded in full in the parity matrix when implementation starts.

| Upstream repository | Package version | Baseline commit | Test files |
| --- | ---: | --- | ---: |
| `state` | `6.7.6` | `651084c8a322` | 7 |
| `view` | `6.44.2` | `8a90c7f7cd11` | 13 |
| `language` | `6.13.1` | `21a380682866` | 3 |
| `commands` | `6.11.2` | `2d2511920a72` | 5 |
| `search` | `6.7.3` | `d1153bef3f36` | 3 |
| `autocomplete` | `6.20.4` | `5e4c57ab8d0b` | 1 |
| `lint` | `6.9.8` | `f71583124fa1` | 1 |
| `collab` | `6.1.1` | `bf7e21fc94ec` | 2 |
| `merge` | `6.13.0` | `d206cc871bf9` | 2 |
| `basic-setup` (`codemirror` package) | `6.0.2` | `62c0e6c5249f` | 0 |
| `legacy-modes` | `6.5.5` | `cee55a6909d5` | 0 |
| `language-data` | `6.5.2` | `57b6279a0202` | 0 |
| `theme-one-dark` | `6.1.3` | `c752a5db84fe` | 0 |
| `lang-angular` | `0.1.4` | `b8c583a32c0b` | 0 |
| `lang-cpp` | `6.0.3` | `c403d8b81f33` | 0 |
| `lang-css` | `6.3.1` | `aa4f214bced0` | 0 |
| `lang-go` | `6.0.1` | `cefe86f7a4ff` | 1 |
| `lang-html` | `6.4.12` | `de1fbd825c6f` | 1 |
| `lang-java` | `6.0.2` | `332f8781cfb4` | 0 |
| `lang-javascript` | `6.2.5` | `752304c598da` | 2 |
| `lang-jinja` | `6.0.1` | `e317d9b9da2a` | 2 |
| `lang-json` | `6.0.2` | `2aea18b040b1` | 0 |
| `lang-liquid` | `6.3.4` | `2afa0e211015` | 1 |
| `lang-less` | `6.0.2` | `907f1562b01b` | 1 |
| `lang-markdown` | `6.5.3` | `7c1d1986d689` | 1 |
| `lang-php` | `6.0.2` | `dac51649add5` | 0 |
| `lang-python` | `6.2.1` | `9a0b77bf20a8` | 1 |
| `lang-rust` | `6.0.2` | `69962a08f7fd` | 0 |
| `lang-sass` | `6.0.2` | `dca4bf7f8c7d` | 0 |
| `lang-sql` | `6.10.0` | `8b1ad59c35d7` | 2 |
| `lang-vue` | `0.1.3` | `34c857175b11` | 0 |
| `lang-wast` | `6.0.2` | `fa810c19253e` | 0 |
| `lang-xml` | `6.1.0` | `6b5db8226c52` | 1 |
| `lang-yaml` | `6.1.3` | `3dede7cef6b1` | 0 |

The core packages alone contain roughly 1,149 upstream test cases by a conservative syntactic count. That count excludes most tests in upstream Lezer parser repositories. The count must be recomputed against the canonical baseline in the detailed parity matrix before implementation is considered complete.

### 3.1 External parser/runtime dependencies

CodeMirror language packages depend on Lezer packages and small JavaScript runtime libraries. Full native behavior therefore requires OCaml implementations or semantically exact equivalents for:

- `@lezer/common`
- `@lezer/highlight`
- `@lezer/lr`
- `@lezer/cpp`
- `@lezer/css`
- `@lezer/go`
- `@lezer/html`
- `@lezer/java`
- `@lezer/javascript`
- `@lezer/json`
- `@lezer/markdown`
- `@lezer/php`
- `@lezer/python`
- `@lezer/rust`
- `@lezer/sass`
- `@lezer/xml`
- `@lezer/yaml`
- `@marijn/find-cluster-break`
- `crelt`
- `style-mod`
- `w3c-keyname`

For Melange, JavaScript interop may be used only behind typed OCaml interfaces when a temporary bridge is necessary. Native targets must not depend on a JavaScript runtime. Temporary interop does not satisfy final native parity.

## 4. Functional scope

The full target scope is every public behavior in the upstream packages listed above:

1. **State and text core**
   - Immutable text tree and text iteration
   - UTF-16-compatible position semantics where required for upstream parity
   - Unicode code point and grapheme cluster behavior
   - Lines, columns, character categories
   - Changes, change sets, change descriptions, mapping, inversion, composition
   - Single and multiple selections
   - Range values, range sets, range set builders, span iterators, comparators
   - State effects and effect types
   - Annotations and annotation types
   - Transactions and transaction specs
   - State fields
   - Facets, facet readers, precedence, compartments, extension resolution
   - Editor state construction, reconfiguration, updates, and command dispatch

2. **View core**
   - Editor view lifecycle and configuration
   - View plugins and update listeners
   - Viewport computation and measurement
   - Height maps, block information, line/block layout
   - Decorations, widgets, mark/line/block decorations, atomic ranges, replace decorations
   - Panels, dialogs, tooltips, hover tooltips, gutters, layers, placeholders
   - Selection drawing, rectangular selection, drop cursor, active line, whitespace and special character highlighting
   - Bidirectional text ordering and visual motion
   - Coordinates, position measurement, scrolling, scrolling into view
   - Theme computation and CSS-class semantics on web

3. **Input and interaction**
   - Keyboard events, keymaps, scoped handlers, browser/macOS variants
   - Typing and composition/IME behavior
   - Selection by mouse/pointer, drag/drop, copy/paste/cut
   - DOM mutation/input observation on web
   - Native equivalents through explicit immutable input events
   - Focus, blur, scroll, resize, and platform event ordering

4. **Commands and history**
   - Every exported command and default keymap
   - Cursor/selection movement and modification
   - Insertion, deletion, line operations, comment toggling, indentation
   - Undo/redo, event grouping, selection restoration, branch behavior

5. **Language integration**
   - Language and sublanguage abstraction
   - Incremental parsing, parse contexts, scheduling, tree access
   - Syntax highlighting and highlight styles
   - Folding, indentation, bracket matching
   - Stream parsing and legacy modes
   - Language descriptions and language data
   - Official language package integrations

6. **Search**
   - Search query normalization and compilation
   - Literal, case-insensitive, regexp, whole-word behavior
   - Search cursors and iterators
   - Panel behavior, replace/replace-all, selection matching, go-to-line

7. **Autocomplete**
   - Completion sources, contexts, results, async completion
   - Filtering, ranking, matching, sorting, commit characters
   - Completion state machine, tooltip interaction, apply semantics
   - Snippets and snippet fields
   - Close brackets and word completion

8. **Lint**
   - Diagnostics, severity, actions, markers
   - Lint sources, scheduling, gutter/panel/tooltip behavior

9. **Collaboration**
   - Collab state, shared effects, rebasing, remote transaction application

10. **Merge**
    - Diffing, presentable diffs, chunks, unified and side-by-side merge views
    - Accept/reject chunk behavior and original-document updates

11. **Preset and themes**
    - The `codemirror` meta-package/basic setup behavior
    - One Dark theme
    - Extension composition and ordering identical to upstream

## 5. Behavioral parity contract

### 5.1 Source of truth

Upstream TypeScript source and tests are the source of truth. Documentation is informative but not sufficient when it conflicts with tested behavior.

### 5.2 Exactness

Behavior is considered exact when all of the following match upstream for the same input sequence:

- returned values and public observation points;
- document and selection state after each transaction;
- extension/facet/effect resolution order;
- mappings and inverse mappings;
- event ordering and command outcomes;
- parse trees, highlight tags, indentation, folding, and language data;
- search/autocomplete/lint/collab/merge state transitions;
- visible layout decisions that are backend-defined, modulo documented font metrics;
- error cases and boundary conditions.

### 5.3 TypeScript dynamic behavior

TypeScript APIs sometimes accept loosely shaped objects or JavaScript-null/undefined combinations. OCaml APIs should use precise variants, records, options, and phantom types. Where an exact dynamic JavaScript behavior cannot be represented directly, the OCaml API must provide a total typed equivalent and document the correspondence.

### 5.4 Text indexing

Upstream CodeMirror positions are UTF-16 string offsets because JavaScript strings are UTF-16. This is observable behavior and cannot be replaced arbitrarily with byte offsets or scalar-value indices. The core must either:

- store text in a representation that exposes upstream-compatible UTF-16 positions, or
- maintain a proven-correct mapping layer with no observable drift.

The chosen representation must be documented and covered by Unicode, surrogate-pair, grapheme-cluster, line-ending, and column tests.

### 5.5 Platform differences

Browser-specific behavior must be reproduced on Melange. Native behavior must preserve the same backend-neutral state transitions. Where upstream behavior depends on browser DOM selection, clipboard, IME, CSS layout, or font measurement, the native adapter receives explicit typed events/measurements and the core state machine must make the same decisions for equivalent inputs.

No behavioral difference is accepted merely because a platform lacks a convenient API. Missing platform capabilities are implemented in the adapter or upstream LUI rather than weakening the core contract.

## 6. OCaml architecture

### 6.1 Design principles

- Use immutable persistent data structures for document and editor state.
- Use regular variants for closed state machines and polymorphic variants only for controlled extension points.
- Use records for stable public configuration objects.
- Use `.mli` files as readable contracts for every public module.
- Use first-class modules only where runtime extension requires them.
- Use phantom types where object capabilities must be statically separated.
- Use GADTs for typed effects, annotations, facets, and extension values when they improve type safety without harming ergonomics.
- Use `Result.t` for recoverable failures and reserve exceptions for programmer errors.
- Do not use `Obj.magic` or unsafe type casts.
- Do not disable compiler warnings.
- Avoid needless mutation; where mutation is needed for performance, hide it behind a pure interface.
- Keep implementation details private and expose only intentional API surfaces.

### 6.2 Package layout

The repository is organized as a set of small composable libraries rather than one monolithic library:

```text
src/
  core/             backend-neutral text, changes, selections, ranges, state
  view_model/       backend-neutral viewport, layout, decoration, input state machines
  language/         language integration and parser interfaces
  commands/         command implementations and history
  search/           search state machines and query engine
  autocomplete/     completion state machines and snippets
  lint/             diagnostic state machines
  collab/           collaboration/rebasing logic
  merge/            diff and merge state
  preset/           upstream basic-setup composition and themes
  lezer/            OCaml Lezer runtime and parser interfaces required by language packages
platform/
  melange/          DOM/Melange adapter
  native/           native adapter interfaces and reference implementation
  lui/              future LUI integration layer
test/
  upstream/         ported upstream tests, organized by upstream package
  parity/           cross-backend parity and golden tests
  property/         property-based invariant tests
  melange/          Melange compile/runtime smoke tests
  native/           native-only adapter tests
docs/
  specification.md  this document
  parity-matrix.md  implementation and test coverage matrix
  architecture.md   detailed module contracts as they are implemented
```

Names may be refined during implementation, but module boundaries must remain explicit.

### 6.3 Backend separation

The core has no dependency on DOM, browser JavaScript, LUI, UI toolkits, or native windowing. A backend adapter implements typed capabilities such as:

- text measurement and font metrics;
- layout invalidation and frame scheduling;
- keyboard/pointer/IME/clipboard event delivery;
- selection rendering and hit testing;
- panels, tooltips, gutters, layers, and widget host surfaces;
- scrolling and viewport measurements.

Melange and native implementations may differ in rendering technology, but consume the same backend-neutral view model.

### 6.4 Extension system

CodeMirror's extension system is behaviorally central. The port must preserve:

- extension flattening and ordering;
- facet input collection;
- precedence resolution;
- compartment replacement;
- dynamic facet computation;
- state field initialization and update order;
- transaction filtering and appending.

The OCaml design should make extension values typed and introspectable, but must not erase information needed for exact ordering.

### 6.5 Effects, annotations, and facets

The TypeScript implementation uses dynamically typed values. The OCaml port should represent these using type-safe constructors with existential packaging only at controlled boundaries. Public extension authors must not be able to confuse effect, annotation, or facet payloads accidentally.

### 6.6 Concurrency and asynchrony

Melange uses JavaScript promises/callback behavior where upstream behavior requires it. Native uses explicit effectful schedulers or Eio-compatible abstractions behind small interfaces. Shared logic must not hard-code either runtime.

## 7. Testing strategy

### 7.1 Coverage requirements

Every meaningful upstream test must be represented in this repository. A test may be omitted only when all of the following are documented in `docs/parity-matrix.md`:

- the precise upstream test name/file;
- why it is not meaningful in OCaml or on a particular backend;
- what equivalent invariant is covered instead;
- approval of the divergence.

Tests must not be weakened to fit implementation bugs. If upstream and implementation differ, implementation is wrong unless the user explicitly approves a documented divergence.

### 7.2 Test layers

1. **Direct upstream ports**: one-to-one behavioral cases organized by upstream package and file.
2. **Invariant/property tests**: text/change/selection/range mapping round trips and metamorphic properties.
3. **Cross-backend parity tests**: same transaction/event scripts run through Melange and native adapters with identical observable outputs.
4. **Melange compile and runtime tests**: verify generated JavaScript and DOM interaction in a browser-like environment.
5. **Native tests**: verify backend-neutral state machines and native adapter behavior without a JavaScript runtime.
6. **Integration tests**: full editor scenarios including typing, selection, IME-like composition, search, autocomplete, lint, language parsing, undo/redo, collaboration, and merge.
7. **Regression tests**: every discovered divergence gets a failing test before its fix.

### 7.3 Verification commands

The repository must eventually support at least:

```sh
dune build @all
dune runtest
dune build @melange-tests
dune build @native-tests
```

Exact commands may be refined in the implementation phase. CI must run both native and Melange verification.

## 8. Implementation phasing

Implementation is parallelized with child Devin sessions. Work is split only along boundaries that can be independently developed and merged.

### Phase 0 — specification and scaffold

- This specification.
- Repository licensing, README, agent guidance, Dune project skeleton.
- Test harness and parity matrix.
- Exact upstream reference inventory.

### Phase 1 — state and text core

- Text representation and Unicode semantics.
- Changes, selections, ranges.
- Transactions, state fields, effects, annotations.
- Extension/facet/compartment system.
- Direct upstream state tests.

### Phase 2 — backend-neutral view model

- Decorations and height maps.
- Viewport and layout state.
- Input/selection command state machines.
- Panel/tooltip/gutter/layer models.
- Backend adapter interface.

### Phase 3 — language runtime

- Lezer interfaces and required OCaml runtime.
- Language abstraction, incremental parsing, highlighting.
- Folding, indentation, bracket matching.
- Stream parser and legacy modes.

### Phase 4 — feature packages

- Commands/history.
- Search.
- Autocomplete/snippets/close brackets.
- Lint.
- Collab.
- Merge.
- Preset/basic setup/theme.

### Phase 5 — official language packages

- Port or generate OCaml implementations of upstream language package integrations.
- Implement or port required Lezer grammars.
- Port language tests and parser golden tests.

### Phase 6 — platform adapters

- Melange DOM adapter.
- Native adapter reference implementation.
- LUI integration layer.
- Cross-backend parity harness.

### Phase 7 — application shell

After the editor is functional, a separate simple Lettera-like editor experience may be built using LUI and `codemirror-ml`. It is not an Obsidian clone. Its detailed product scope must be informed by direct research of Lettera and, secondarily, Bear's Markdown editor.

## 9. Parallelization contract

Each child session must receive:

- the exact user requirements;
- the relevant section of this specification;
- the upstream baseline commit/package;
- a narrow module or package ownership boundary;
- an explicit deliverable: branch/PR, tests, report, or adapter implementation;
- a prohibition against weakening tests or hiding parity failures.

Shared foundational types are owned by the coordinator until stabilized. Children may implement independent leaf packages in parallel once those contracts exist.

## 10. Acceptance criteria

The port is complete only when:

1. every public upstream API has an OCaml typed equivalent or a documented intentional API difference;
2. every meaningful upstream test is ported and passing;
3. behavior parity is demonstrated for native and Melange;
4. language integrations pass parser/highlighting golden tests;
5. core editor scenarios pass end-to-end tests on both backends;
6. documentation accurately describes module boundaries, parity status, and remaining platform caveats;
7. no compiler warnings are disabled and no unsafe casts are used;
8. CI validates native and Melange builds/tests.

Until all criteria are met, the README and parity matrix must state the exact incomplete areas rather than implying full parity.

## 11. Licensing and attribution

Upstream CodeMirror is MIT-licensed. This repository must include the MIT license text and upstream copyright attribution. Source files that are close ports of upstream implementation logic should carry appropriate attribution comments. Clean-room architectural documentation may credit upstream as the behavioral reference.

## 12. Current status

This document is the required pre-implementation specification. No implementation is yet claimed. The initial work after this specification is scaffold creation, detailed inventory consolidation from parallel research sessions, and implementation of the state/text core.
