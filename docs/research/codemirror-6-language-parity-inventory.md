# CodeMirror 6 companion packages and language parity inventory

## Scope and baseline

This is the historical full-upstream audit and its original port proposal.
The current product scope covers the 22 official modern language packages
and the 33 modern `language-data` descriptors captured here. The legacy
catalog entries, `legacy-modes`, `streamparser`, and `StreamLanguage` suite
are upstream reference material. The
[language package inventory](../../test/oracle/codemirror-language-packages.json)
and [OCaml case ledger](../../test/oracle/codemirror-ocaml-coverage.json) record
the current extraction and test scope.

Inventory captured November 29, 2026. The authoritative package list is the development workspace at [`codemirror/dev`](https://code.haverbeke.berlin/codemirror/dev/src/commit/fcab058c5b4713a6d3965278589d8ec9960bca70/bin/packages.js). It names 37 shipped packages, including **all 22 official language packages**. This audit concentrates on the four companion packages, the stream parser, the 22 language packages, and the required Lezer dependency closure. The other CodeMirror workspace members appear for dependency and test traceability. GitHub organization inventories are archived snapshots. Canonical CodeMirror and Lezer repositories are on [the CodeMirror forge](https://code.haverbeke.berlin/codemirror) and [the Lezer forge](https://code.haverbeke.berlin/lezer).

For each published package, I checked out npm's `latest` `gitHead` from the canonical repository and verified the source manifest version. I separately fetched each default-branch tip. All 56 published package pins were available, and two additional repositories were inspected at HEAD. The graph uses npm runtime dependency declarations from those releases and labels build and test edges separately. It records declared direct edges, including type-only package dependencies where upstream declares them. The isolated JavaScript verification install deduplicated the official CodeMirror and Lezer runtime packages. The reference for a specific release is its npm artifact and locked dependencies, together with its source and fixture commits.

## Companion packages

| Package | Required behavior |
| --- | --- |
| `codemirror` (repository `basic-setup`) | Exports `EditorView`, `basicSetup`, and `minimalSetup`. Preserve extension composition and key binding order. Basic setup enables line numbers, active gutter/line styling, special characters, history, folding, custom selections and drop cursor, multiple selections, indent-on-input, fallback syntax highlighting, bracket matching and closing, autocompletion, rectangular selection and crosshair, and selection-match highlighting. Its keymaps are ordered close-brackets, default, search, history, fold, completion, lint. Minimal setup composes special characters, history, custom selection drawing, fallback highlighting, default bindings and history bindings. Neither preset configures a language. |
| `@codemirror/language-data` | Exports the ordered `languages` catalog, with 143 descriptors (33 modern, 110 legacy). Match names, normalized aliases, file extensions and filename regexes with upstream precedence and fuzzy matching. Retain the memoized, asynchronous `LanguageDescription.load` contract, including retry behavior after rejection. The catalog selects modern language variants, such as TSX and SQL dialects, and wraps legacy mode exports through `StreamLanguage.define`. It imports 21 of the 22 official modern packages. `lang-lezer` remains a supported standalone package. |
| `@codemirror/legacy-modes` | Exposes 103 public `mode/*` subpaths with 152 named runtime exports, including configurable factories, named dialects and the `simple-mode` helper. The registry uses 94 distinct legacy subpaths, so implementing only its descriptors would miss public modules and variants. Maintain token output, copied or resumable state, indentation, language metadata, and per-mode edge cases across edits. This is the stream-mode collection shipped for CM6. |
| `@codemirror/theme-one-dark` | Exports `color`, `oneDarkTheme`, `oneDarkHighlightStyle`, and `oneDark`. Preserve the raw palette, syntax tag precedence and resolved styles, dark facet, and UI states such as active gutter, selected search match, bracket match, autocomplete selection, and tooltip. Browser verification should compare resolved style and editor state. A native host should test corresponding rendered styles. |
| `@codemirror/streamparser` | Exports the runtime `StringStream` and the public `StreamParser<State>` contract. Used by both the core language package and packaged legacy modes. Preserve cursor and column operations, tab stops, matching, backup, token type mapping, state copies, and the interaction with viewport-limited incremental parsing. |

The pre-6 package `@codemirror/basic-setup@0.20.0` is deprecated in favor of `codemirror`. The similarly named `@codemirror/stream-parser@0.19.9` was folded into `@codemirror/language`; the current `@codemirror/streamparser` is a separate package. Older pre-6 repositories such as text, history, panel, tooltip and fold are represented by their current CM6 APIs. [Deprecated setup release](https://registry.npmjs.org/@codemirror/basic-setup/latest) · [Deprecated stream-parser release](https://registry.npmjs.org/@codemirror/stream-parser/latest)

## Official language responsibilities

Names in the table stand for `@codemirror/lang-<name>`. For every adapter, carry forward its exported options, syntax-tree shape and spans, error recovery, tag assignments, language data, and its registered editor behavior. The examples in the right column are additional work that a bare parser cannot supply.

| Language package | Parser source | Editor behavior and variants to retain |
| --- | --- | --- |
| angular | Local `angular.grammar`, HTML, JavaScript | Angular template interpolation, identifiers and binding/event/statement contexts, configurable HTML base and nested JavaScript behavior. |
| cpp | `@lezer/cpp` | C and C++ catalog entries, indentation, folding and comments. |
| css | `@lezer/css` | CSS schemas and completions, variable-aware completion source used by related adapters, indentation and folding. |
| go | `@lezer/go` | Local completion in scope, snippets, indentation, folding and comments. |
| html | `@lezer/html`, CSS and JavaScript | Mixed script/style and attribute parsing, custom nested languages, schema-based completion, auto-close tags, dialect/configuration for matching and self-closing tags. |
| java | `@lezer/java` | Java language data, indentation, comments and folding. |
| javascript | `@lezer/javascript` | JS, TS, JSX and TSX; local and supplied-scope completion, snippets, indentation/folding, JSX tag closing, and the adapter for a caller-supplied ESLint engine. |
| jinja | Local `jinja.grammar`, HTML | Template interpolation, tags, comments and raw regions; configurable completion, HTML nesting and closing-brace input handling. |
| json | `@lezer/json` | JSON editor behavior and `jsonParseLinter`, including the reference JavaScript engine's error-position behavior. |
| less | Local `less.grammar` | Less syntax and CSS-based completions, including Less variable contexts. |
| lezer | `@lezer/lezer` | Editor support for Lezer grammar source. Highlighting or editing a grammar does not require a production grammar compiler. |
| liquid | Local `liquid.grammar`, HTML | Template tags, variable/filter completion, raw regions, HTML nesting and closing-brace input handling. |
| markdown | `@lezer/markdown`, HTML | CommonMark and extended Markdown presets, parser extensions, code-fence and HTML nesting, lazy language descriptions, markup-aware Enter/Backspace, HTML completions, section folding and URL-paste-to-link behavior. The default `markdown()` base is CommonMark. |
| php | `@lezer/php`, HTML | Mixed PHP/HTML, caller-configurable base language and plain PHP mode, indentation, comments and folding. |
| python | `@lezer/python` | Python indentation, completion and snippets, folding and comments. |
| rust | `@lezer/rust` | Rust indentation, folding and language metadata. |
| sass | `@lezer/sass` | SCSS and indented Sass dialects, CSS-based completions and Sass token contexts. |
| sql | Local `sql.grammar` and tokenizers | Configurable dialect, schema, identifier quoting and keyword completion. Ship StandardSQL, PostgreSQL, MySQL, MariaSQL, MSSQL, SQLite, Cassandra/CQL and PLSQL. Keep the legacy SQL modes as independent exports. |
| vue | Local `vue.grammar`, HTML, JavaScript | Vue template expressions, script-bearing directives and configurable HTML base. |
| wast | Local `wast.grammar` | WebAssembly text language, indentation, folding and comments. |
| xml | `@lezer/xml` | Configurable schema-based element, attribute, value and close-tag completion, with the auto-close input extension. |
| yaml | `@lezer/yaml` plus local `frontmatter.grammar` | YAML editor behavior and `yamlFrontmatter({content})` for embedding the caller's chosen language after frontmatter. |

## Lezer boundary

- **Runtime primitives**. `common` supplies compact syntax trees, typed node metadata, tree cursors, fragments and mixed-language overlays. `lr` supplies incremental LR/GLR execution, recovery, dialect/top-rule selection, external tokenizers, specializers and context tracking. `highlight` supplies the tag taxonomy and tag matching, including modifier and ancestor semantics. These are dependency behavior visible through CodeMirror and are required for both targets. [Lezer reference](https://lezer.codemirror.net/docs/ref/)
- **Separate parser ecosystem used by the official adapters**. Fourteen LR grammar packages plus the hand-written `@lezer/markdown` are in the required dependency closure. Their grammars, generated tables, semantic props, external JavaScript tokenizers and language-specific context rules must have equivalent native and Melange behavior. Markdown has its own incremental parser, CommonMark fixtures and extensions. The eight local CodeMirror grammar files remain part of their adapters. Third-party language packages and arbitrary language tooling are an open ecosystem. Their extension points should remain usable through the documented language, parser, highlighter and completion interfaces.
- **Build-time Lezer**. `generator` compiles `.grammar` files, exposes a CLI and library, and supplies the fixture helper `@lezer/generator/dist/test`. `@codemirror/buildhelper` is the build/test tool for the CodeMirror workspace and can invoke Lezer generation for local grammar imports. The generator can remain an upstream offline tool for CM6 parity, provided shipped grammars are reproducible and the runtime tests exercise the resulting native parser. An OCaml generator would be a separate Lezer tooling deliverable for arbitrary grammar authoring without a JavaScript build tool. Running its grammar-construction tests against the pinned generator and porting the runtime/parser checks that use its fixtures are both required for traceability.
- **CodeMirror boundary cases**. `lang-example` is the upstream template, with placeholder implementation and example tests, outside the official workspace roster. Its sample grammar can become a useful extension authoring test. Historical CM1/CM5 and beta package APIs, sites and demos, build scripts and community packages are outside the shipped CM6 behavior boundary. The adapters around caller-provided services remain scope, including ESLint and the LSP client. The implementations of ESLint and language servers remain their respective ecosystems. LSP client is explicitly listed as core in `codemirror/dev`. Its published dependencies include `marked` and `vscode-languageserver-protocol`.

## Test evidence and uncovered surfaces

The source inventory below records every tracked `test/` path at the release pins, including supporting files. CodeMirror's workspace delegates discovery to `@codemirror/buildhelper`, distinguishing Node and browser suites through `test-*` and `webtest-*`. A manifest bearing `cm-runtests` does not by itself establish that a local suite exists. The Lezer LR repo points to the generator repo for its tests. The Lezer highlight repo has no local suite, making direct highlight differential tests important.

I ran the checked-in release tests for each of the 10 official adapters with its own Node suite, the core language package's three Node suites, and every file-based or TypeScript Node suite in the listed Lezer packages. The runner transpiled fixture harness TypeScript to ESM and bound distribution imports to the exact npm artifacts in a shared Node 24.21.0 install with Mocha 11.7.5 and esbuild 0.25.12. It preserved authored cases and fixture contents. It executed **2,318 named cases, with 2,311 passes and seven failures**. The complete case-title manifest is below. Other CodeMirror core suites and browser suites were inventoried by source path. They were outside this execution. The research did not build or run the OCaml port.

The pinned `@lezer/html@1.3.13` fixture **Parses multiple unfinished tags in a row** expects three trailing recovery nodes that the locked JS parser does not emit. Replacing only that fixture file with its recorded canonical HEAD version, which removes the trailing nodes from the expectation, passes all 51 HTML cases. Six `@lezer/yaml@1.0.4` YAML spec cases disagree on `Comment` placement or presence with the combined latest-release dependencies. They also fail with YAML's pinned grammar regenerated using the documented `--names` mode and the locked generator. The cause of the YAML discrepancies remains unresolved. Keep every failing case and record both the released oracle output and authored expected tree in the spec. [HTML release fixture](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/tags.txt) · [HTML updated fixture](https://code.haverbeke.berlin/lezer/html/src/commit/99afdfc52ffec68285751eab356aee6d2befdc8e/test/tags.txt) · [YAML spec fixture](https://code.haverbeke.berlin/lezer/yaml/src/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd/test/spec.txt)

I also imported every legacy subpath from its published artifact and exercised all 143 registry loaders. Every descriptor resolved to a `LanguageSupport` or the equivalent upstream object and reused its initial load promise and resolved support. This checks availability and memoization. Create behavior cases for filename/alias precedence, failure and retry, loading order, and every public mode export, configuration and dialect. Add direct differential coverage for basic/minimal composition, One Dark resolved styles, highlight modifiers and mounted trees, and official adapters without a local suite. Important editor-level gaps include JSX/HTML/XML/Jinja input handling, Markdown paste and fenced-language loading, YAML frontmatter, embedded PHP, and Vue/Angular templates. Test JSON lint message/offsets against the agreed JavaScript reference engine because CodeMirror forwards its parser errors.

## Historical implementation proposal

1. **Freeze the reference and acceptance contract.** Commit the release source pins, npm artifact versions and resolution, test IDs and source locations, plus the accepted status of HEAD-only changes. Define typed public entry points, document coordinate units and node/tag identity, and record the fixture failures above before writing the port. Use the CodeMirror 6 workspace roster for package closure. Track every shipped legacy export even when a registry alias or modern adapter appears to cover the same language.
2. **Establish shared OCaml parser and stream contracts.** Port the tree/fragment/cursor/mixed parsing behavior, LR runtime, tag system, and stream abstraction. Use abstract module interfaces for trees and positions, typed metadata keys and state, and records/variants for grammar configuration, input events and optional callbacks. Keep UTF-16 positions observable in the parity API, including astral characters, CRLF, lone surrogates where the host supports them, tab handling and partial ranges. Use verified offline generation or extraction to bring upstream tables into OCaml data with a versioned decoder. Port handwritten tokenizers and context trackers as OCaml. Verify native execution without a JavaScript runtime and use the same OCaml parser modules through Melange.
3. **Parallelize once the contracts are frozen.** Run children on parser/highlighting, independent grammar packages, stream-mode groups, and setup/theme/registry work. Let JavaScript and CSS reach parser/adapter acceptance early so HTML works as a dependency for Markdown, PHP, Jinja, Liquid, Angular and Vue. Form separate children for SQL, Markdown, XML/YAML and adapter-specific completion/lint tests. Keep canonical shared interfaces with an owner and give each child unique package and fixture ownership. Require a fixture ledger and a runnable two-backend result per package before integration.
4. **Run the editor-level acceptance matrix.** Execute all applicable upstream cases under both OCaml targets with shared expected behavior. Use browser automation for Melange DOM/input/clipboard/IME and a real native host's input, clipboard, layout, accessibility and rendering tests for comparable interactions. Compare traces (document, selection, transactions, completion, syntax tree, highlights, diagnostics and layout/style outcomes where applicable). Browser-only mechanics can be mapped to a named native analogue when the host contract supports one. Re-evaluate any host capability gap before claiming parity.
5. **Gate completion on the entire pinned official scope.** Every official package, public operation, catalog entry, mode export, behavior-bearing parser dependency and upstream test needs a traceable status. Tests without a direct equivalent need explicit mapping and evidence. Keep oracle/fixture discrepancies visible. Milestones can merge independently once each slice passes, while the full-parity claim waits for the complete matrix.

Generated data and oracle tools need documented source paths, versions, license notices and reproducible commands. In particular, a generated parser table's format alone does not capture external code, node properties, metadata, or recoverable and mixed-language behavior. Pin those inputs and compare incremental and full parsing as well as structure, positions, tags and recovery.

## Appendix A — package and commit inventory

The release column is the npm version. HEAD is given where it differs from the release source. `dev` and `lang-example` are source-only rows. Package names link to the release-source manifest.

| Package or repository | Role | npm | Checkout commit | Canonical HEAD if different |
| --- | --- | --- | --- | --- |
| [`@codemirror/lang-angular`](https://code.haverbeke.berlin/codemirror/lang-angular/src/commit/55bf1cdebf806484d223c694f8b84584a54d5794/package.json) | CodeMirror language | 0.1.4 | [`55bf1cdebf806484d223c694f8b84584a54d5794`](https://code.haverbeke.berlin/codemirror/lang-angular/commit/55bf1cdebf806484d223c694f8b84584a54d5794) | [`b8c583a32c0b3a159f9c05b1eab9067ba000d43d`](https://code.haverbeke.berlin/codemirror/lang-angular/commit/b8c583a32c0b3a159f9c05b1eab9067ba000d43d) |
| [`@codemirror/lang-cpp`](https://code.haverbeke.berlin/codemirror/lang-cpp/src/commit/6abf50cbc667c1fcebbf37d6d70c8e159eb41090/package.json) | CodeMirror language | 6.0.3 | [`6abf50cbc667c1fcebbf37d6d70c8e159eb41090`](https://code.haverbeke.berlin/codemirror/lang-cpp/commit/6abf50cbc667c1fcebbf37d6d70c8e159eb41090) | [`c403d8b81f33ba14e2e2a6a9e024065b96c3ab63`](https://code.haverbeke.berlin/codemirror/lang-cpp/commit/c403d8b81f33ba14e2e2a6a9e024065b96c3ab63) |
| [`@codemirror/lang-css`](https://code.haverbeke.berlin/codemirror/lang-css/src/commit/253b0baa868d87d0a57fd9e1ac5415b20881ccaf/package.json) | CodeMirror language | 6.3.1 | [`253b0baa868d87d0a57fd9e1ac5415b20881ccaf`](https://code.haverbeke.berlin/codemirror/lang-css/commit/253b0baa868d87d0a57fd9e1ac5415b20881ccaf) | [`aa4f214bced0d07f04dcebee1345ffe650877896`](https://code.haverbeke.berlin/codemirror/lang-css/commit/aa4f214bced0d07f04dcebee1345ffe650877896) |
| [`codemirror/lang-example`](https://code.haverbeke.berlin/codemirror/lang-example/src/commit/dc8b339f9422bade2e08cab549b1e4e7955dd39a/package.json) | Development source | — | [`dc8b339f9422bade2e08cab549b1e4e7955dd39a`](https://code.haverbeke.berlin/codemirror/lang-example/commit/dc8b339f9422bade2e08cab549b1e4e7955dd39a) | — |
| [`@codemirror/lang-go`](https://code.haverbeke.berlin/codemirror/lang-go/src/commit/b6aa0b765989c9bc0924def77fdef2f25be5ca70/package.json) | CodeMirror language | 6.0.1 | [`b6aa0b765989c9bc0924def77fdef2f25be5ca70`](https://code.haverbeke.berlin/codemirror/lang-go/commit/b6aa0b765989c9bc0924def77fdef2f25be5ca70) | [`cefe86f7a4ff51357d53cda50f5b60a075cb7416`](https://code.haverbeke.berlin/codemirror/lang-go/commit/cefe86f7a4ff51357d53cda50f5b60a075cb7416) |
| [`@codemirror/lang-html`](https://code.haverbeke.berlin/codemirror/lang-html/src/commit/de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036/package.json) | CodeMirror language | 6.4.12 | [`de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036`](https://code.haverbeke.berlin/codemirror/lang-html/commit/de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036) | — |
| [`@codemirror/lang-java`](https://code.haverbeke.berlin/codemirror/lang-java/src/commit/a75c10204fccf9b42d1172208a5eb7799a54c11e/package.json) | CodeMirror language | 6.0.2 | [`a75c10204fccf9b42d1172208a5eb7799a54c11e`](https://code.haverbeke.berlin/codemirror/lang-java/commit/a75c10204fccf9b42d1172208a5eb7799a54c11e) | [`332f8781cfb4f3011adc1e9f8e7cc3621fae5d4e`](https://code.haverbeke.berlin/codemirror/lang-java/commit/332f8781cfb4f3011adc1e9f8e7cc3621fae5d4e) |
| [`@codemirror/lang-javascript`](https://code.haverbeke.berlin/codemirror/lang-javascript/src/commit/a202a000e8d3d107d1c340db933d9f09a828308a/package.json) | CodeMirror language | 6.2.5 | [`a202a000e8d3d107d1c340db933d9f09a828308a`](https://code.haverbeke.berlin/codemirror/lang-javascript/commit/a202a000e8d3d107d1c340db933d9f09a828308a) | [`752304c598da12042525d696ec8b8f40972db692`](https://code.haverbeke.berlin/codemirror/lang-javascript/commit/752304c598da12042525d696ec8b8f40972db692) |
| [`@codemirror/lang-jinja`](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c/package.json) | CodeMirror language | 6.0.1 | [`e317d9b9da2ab0e04ad8f181348870ca44c18e1c`](https://code.haverbeke.berlin/codemirror/lang-jinja/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c) | — |
| [`@codemirror/lang-json`](https://code.haverbeke.berlin/codemirror/lang-json/src/commit/ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85/package.json) | CodeMirror language | 6.0.2 | [`ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85`](https://code.haverbeke.berlin/codemirror/lang-json/commit/ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85) | [`2aea18b040b12ed6e2066947caba33ae5b9631ff`](https://code.haverbeke.berlin/codemirror/lang-json/commit/2aea18b040b12ed6e2066947caba33ae5b9631ff) |
| [`@codemirror/lang-less`](https://code.haverbeke.berlin/codemirror/lang-less/src/commit/a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c/package.json) | CodeMirror language | 6.0.2 | [`a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c`](https://code.haverbeke.berlin/codemirror/lang-less/commit/a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c) | [`907f1562b01bad285a3642b213215f5b046c3c82`](https://code.haverbeke.berlin/codemirror/lang-less/commit/907f1562b01bad285a3642b213215f5b046c3c82) |
| [`@codemirror/lang-lezer`](https://code.haverbeke.berlin/codemirror/lang-lezer/src/commit/b963aba946a100f1210ded02f4b39bef40019c12/package.json) | CodeMirror language | 6.0.2 | [`b963aba946a100f1210ded02f4b39bef40019c12`](https://code.haverbeke.berlin/codemirror/lang-lezer/commit/b963aba946a100f1210ded02f4b39bef40019c12) | [`3efbc0d915e6eab839b82324e456196e18704943`](https://code.haverbeke.berlin/codemirror/lang-lezer/commit/3efbc0d915e6eab839b82324e456196e18704943) |
| [`@codemirror/lang-liquid`](https://code.haverbeke.berlin/codemirror/lang-liquid/src/commit/2afa0e21101505fdf5f433c14c5f757f90115179/package.json) | CodeMirror language | 6.3.4 | [`2afa0e21101505fdf5f433c14c5f757f90115179`](https://code.haverbeke.berlin/codemirror/lang-liquid/commit/2afa0e21101505fdf5f433c14c5f757f90115179) | — |
| [`@codemirror/lang-markdown`](https://code.haverbeke.berlin/codemirror/lang-markdown/src/commit/7c1d1986d689b603d4e65e2b578a008321e764b4/package.json) | CodeMirror language | 6.5.3 | [`7c1d1986d689b603d4e65e2b578a008321e764b4`](https://code.haverbeke.berlin/codemirror/lang-markdown/commit/7c1d1986d689b603d4e65e2b578a008321e764b4) | — |
| [`@codemirror/lang-php`](https://code.haverbeke.berlin/codemirror/lang-php/src/commit/ce25655e29f32714d3f9b7b3732084445821907d/package.json) | CodeMirror language | 6.0.2 | [`ce25655e29f32714d3f9b7b3732084445821907d`](https://code.haverbeke.berlin/codemirror/lang-php/commit/ce25655e29f32714d3f9b7b3732084445821907d) | [`dac51649add532d736ae8740e2164c13b87c17c3`](https://code.haverbeke.berlin/codemirror/lang-php/commit/dac51649add532d736ae8740e2164c13b87c17c3) |
| [`@codemirror/lang-python`](https://code.haverbeke.berlin/codemirror/lang-python/src/commit/b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47/package.json) | CodeMirror language | 6.2.1 | [`b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47`](https://code.haverbeke.berlin/codemirror/lang-python/commit/b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47) | [`9a0b77bf20a8c2ecf3eba47b1a64b4aff0ab3609`](https://code.haverbeke.berlin/codemirror/lang-python/commit/9a0b77bf20a8c2ecf3eba47b1a64b4aff0ab3609) |
| [`@codemirror/lang-rust`](https://code.haverbeke.berlin/codemirror/lang-rust/src/commit/b78f62a7f3457c876f823460dc1123130a96ffa0/package.json) | CodeMirror language | 6.0.2 | [`b78f62a7f3457c876f823460dc1123130a96ffa0`](https://code.haverbeke.berlin/codemirror/lang-rust/commit/b78f62a7f3457c876f823460dc1123130a96ffa0) | [`69962a08f7fdb6a78d79912de183a80396ffb2b1`](https://code.haverbeke.berlin/codemirror/lang-rust/commit/69962a08f7fdb6a78d79912de183a80396ffb2b1) |
| [`@codemirror/lang-sass`](https://code.haverbeke.berlin/codemirror/lang-sass/src/commit/ecf8367100b898a2ee8b0ba9fdeda787d0acced6/package.json) | CodeMirror language | 6.0.2 | [`ecf8367100b898a2ee8b0ba9fdeda787d0acced6`](https://code.haverbeke.berlin/codemirror/lang-sass/commit/ecf8367100b898a2ee8b0ba9fdeda787d0acced6) | [`dca4bf7f8c7df20180cc86960114123a2553edc2`](https://code.haverbeke.berlin/codemirror/lang-sass/commit/dca4bf7f8c7df20180cc86960114123a2553edc2) |
| [`@codemirror/lang-sql`](https://code.haverbeke.berlin/codemirror/lang-sql/src/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a/package.json) | CodeMirror language | 6.10.0 | [`62abf00f18da6146b8de63f654a48b0faabd9f7a`](https://code.haverbeke.berlin/codemirror/lang-sql/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a) | [`8b1ad59c35d7ccee9447f0e657645005df52638d`](https://code.haverbeke.berlin/codemirror/lang-sql/commit/8b1ad59c35d7ccee9447f0e657645005df52638d) |
| [`@codemirror/lang-vue`](https://code.haverbeke.berlin/codemirror/lang-vue/src/commit/50efb40d5a538b9397953b4eb51d94d984ab9efa/package.json) | CodeMirror language | 0.1.3 | [`50efb40d5a538b9397953b4eb51d94d984ab9efa`](https://code.haverbeke.berlin/codemirror/lang-vue/commit/50efb40d5a538b9397953b4eb51d94d984ab9efa) | [`34c857175b11eff080107d70e52c2a74378db388`](https://code.haverbeke.berlin/codemirror/lang-vue/commit/34c857175b11eff080107d70e52c2a74378db388) |
| [`@codemirror/lang-wast`](https://code.haverbeke.berlin/codemirror/lang-wast/src/commit/3739cffcc59c4c0a443ef78329a2b281fe71ab7c/package.json) | CodeMirror language | 6.0.2 | [`3739cffcc59c4c0a443ef78329a2b281fe71ab7c`](https://code.haverbeke.berlin/codemirror/lang-wast/commit/3739cffcc59c4c0a443ef78329a2b281fe71ab7c) | [`fa810c19253e951137863dcae7e4b65e80bb3351`](https://code.haverbeke.berlin/codemirror/lang-wast/commit/fa810c19253e951137863dcae7e4b65e80bb3351) |
| [`@codemirror/lang-xml`](https://code.haverbeke.berlin/codemirror/lang-xml/src/commit/6fb53b56f59167def8d13f6838113c7f09c70984/package.json) | CodeMirror language | 6.1.0 | [`6fb53b56f59167def8d13f6838113c7f09c70984`](https://code.haverbeke.berlin/codemirror/lang-xml/commit/6fb53b56f59167def8d13f6838113c7f09c70984) | [`6b5db8226c5209ce46dcccac45d013f234c85fab`](https://code.haverbeke.berlin/codemirror/lang-xml/commit/6b5db8226c5209ce46dcccac45d013f234c85fab) |
| [`@codemirror/lang-yaml`](https://code.haverbeke.berlin/codemirror/lang-yaml/src/commit/1a5b4f7d1e5692181aa55c2dbad94da07b8ed944/package.json) | CodeMirror language | 6.1.3 | [`1a5b4f7d1e5692181aa55c2dbad94da07b8ed944`](https://code.haverbeke.berlin/codemirror/lang-yaml/commit/1a5b4f7d1e5692181aa55c2dbad94da07b8ed944) | [`3dede7cef6b188f3285231b2181ba342b5868124`](https://code.haverbeke.berlin/codemirror/lang-yaml/commit/3dede7cef6b188f3285231b2181ba342b5868124) |
| [`codemirror`](https://code.haverbeke.berlin/codemirror/basic-setup/src/commit/76462c05acb10fe77e0f04edd7fcddfeb9987abd/package.json) | CodeMirror companion | 6.0.2 | [`76462c05acb10fe77e0f04edd7fcddfeb9987abd`](https://code.haverbeke.berlin/codemirror/basic-setup/commit/76462c05acb10fe77e0f04edd7fcddfeb9987abd) | [`62c0e6c5249f90cd4261624a2423bcf68ccb6b91`](https://code.haverbeke.berlin/codemirror/basic-setup/commit/62c0e6c5249f90cd4261624a2423bcf68ccb6b91) |
| [`@codemirror/language-data`](https://code.haverbeke.berlin/codemirror/language-data/src/commit/e0a0578fc1d1d678bec348fd409d0100a834be34/package.json) | CodeMirror companion | 6.5.2 | [`e0a0578fc1d1d678bec348fd409d0100a834be34`](https://code.haverbeke.berlin/codemirror/language-data/commit/e0a0578fc1d1d678bec348fd409d0100a834be34) | [`57b6279a0202070b7c5c0127eb4daa9866d287d5`](https://code.haverbeke.berlin/codemirror/language-data/commit/57b6279a0202070b7c5c0127eb4daa9866d287d5) |
| [`@codemirror/legacy-modes`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/package.json) | CodeMirror companion | 6.5.5 | [`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`](https://code.haverbeke.berlin/codemirror/legacy-modes/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7) | — |
| [`@codemirror/theme-one-dark`](https://code.haverbeke.berlin/codemirror/theme-one-dark/src/commit/5c4c69e48964fab6b3fbb2b60501533ff69d5238/package.json) | CodeMirror companion | 6.1.3 | [`5c4c69e48964fab6b3fbb2b60501533ff69d5238`](https://code.haverbeke.berlin/codemirror/theme-one-dark/commit/5c4c69e48964fab6b3fbb2b60501533ff69d5238) | [`c752a5db84fefeff5dc4887b649c03332bec5289`](https://code.haverbeke.berlin/codemirror/theme-one-dark/commit/c752a5db84fefeff5dc4887b649c03332bec5289) |
| [`@codemirror/state`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/package.json) | CodeMirror core | 6.7.6 | [`651084c8a322b3a19b2bb3e00eee7d4a61d641af`](https://code.haverbeke.berlin/codemirror/state/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af) | — |
| [`@codemirror/view`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/package.json) | CodeMirror core | 6.44.2 | [`139478818ccfd18b2625d3b6a7e5449087065225`](https://code.haverbeke.berlin/codemirror/view/commit/139478818ccfd18b2625d3b6a7e5449087065225) | [`8a90c7f7cd110aab365568221c37a3faa12794b8`](https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8) |
| [`@codemirror/commands`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/package.json) | CodeMirror core | 6.11.2 | [`2d2511920a7201ba65e3a9d86e5bd941aef8dc25`](https://code.haverbeke.berlin/codemirror/commands/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25) | — |
| [`@codemirror/search`](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/package.json) | CodeMirror core | 6.7.3 | [`d1153bef3f36e9576108f928f0bc3251ff7ba4c9`](https://code.haverbeke.berlin/codemirror/search/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9) | — |
| [`@codemirror/language`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/package.json) | CodeMirror core | 6.13.1 | [`21a38068286652eceb17d8e02da88cbed52f8263`](https://code.haverbeke.berlin/codemirror/language/commit/21a38068286652eceb17d8e02da88cbed52f8263) | — |
| [`@codemirror/autocomplete`](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/package.json) | CodeMirror core | 6.20.4 | [`5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc`](https://code.haverbeke.berlin/codemirror/autocomplete/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc) | — |
| [`@codemirror/lint`](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/package.json) | CodeMirror core | 6.9.8 | [`f71583124fa13052d0ac1c5ead5813448a429353`](https://code.haverbeke.berlin/codemirror/lint/commit/f71583124fa13052d0ac1c5ead5813448a429353) | — |
| [`@codemirror/merge`](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/package.json) | CodeMirror core | 6.13.0 | [`d206cc871bf9f8bdaaa46e1030265da8bce468b5`](https://code.haverbeke.berlin/codemirror/merge/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5) | — |
| [`@codemirror/collab`](https://code.haverbeke.berlin/codemirror/collab/src/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327/package.json) | CodeMirror core | 6.1.1 | [`b793fbc1992bdcad24e7c366b12b4c1e8d245327`](https://code.haverbeke.berlin/codemirror/collab/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327) | [`bf7e21fc94eca5fdea5212cadc8be725bd72d3df`](https://code.haverbeke.berlin/codemirror/collab/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df) |
| [`@codemirror/lsp-client`](https://code.haverbeke.berlin/codemirror/lsp-client/src/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed/package.json) | CodeMirror core | 6.3.1 | [`dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed`](https://code.haverbeke.berlin/codemirror/lsp-client/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed) | [`0cab5c8f8aca1938df4b5e071f3a42775a2c0614`](https://code.haverbeke.berlin/codemirror/lsp-client/commit/0cab5c8f8aca1938df4b5e071f3a42775a2c0614) |
| [`@codemirror/streamparser`](https://code.haverbeke.berlin/codemirror/streamparser/src/commit/e8750deb555c08c6b9cea9956daf748c23e3da92/package.json) | CodeMirror companion | 6.0.0 | [`e8750deb555c08c6b9cea9956daf748c23e3da92`](https://code.haverbeke.berlin/codemirror/streamparser/commit/e8750deb555c08c6b9cea9956daf748c23e3da92) | — |
| [`codemirror/dev`](https://code.haverbeke.berlin/codemirror/dev/src/commit/fcab058c5b4713a6d3965278589d8ec9960bca70/package.json) | Development source | — | [`fcab058c5b4713a6d3965278589d8ec9960bca70`](https://code.haverbeke.berlin/codemirror/dev/commit/fcab058c5b4713a6d3965278589d8ec9960bca70) | — |
| [`@lezer/common`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/package.json) | Lezer runtime | 1.5.7 | [`885cff0d1b1623eb4c684ae2dda0e14624cb4543`](https://code.haverbeke.berlin/lezer/common/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543) | — |
| [`@lezer/cpp`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/package.json) | Lezer grammar/parser | 1.1.6 | [`c6585ded0c374a238e5deb822df848ee145548f6`](https://code.haverbeke.berlin/lezer/cpp/commit/c6585ded0c374a238e5deb822df848ee145548f6) | — |
| [`@lezer/css`](https://code.haverbeke.berlin/lezer/css/src/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5/package.json) | Lezer grammar/parser | 1.3.9 | [`78087d942b033f4e5979ca12dfbea76ea2b881a5`](https://code.haverbeke.berlin/lezer/css/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5) | — |
| [`@lezer/generator`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/package.json) | Lezer tooling | 1.8.1 | [`fb36fac862d045f012c45b0162c8cd826e5529c0`](https://code.haverbeke.berlin/lezer/generator/commit/fb36fac862d045f012c45b0162c8cd826e5529c0) | [`e1507d7655cf8a02563fdfd7004fab6e57937643`](https://code.haverbeke.berlin/lezer/generator/commit/e1507d7655cf8a02563fdfd7004fab6e57937643) |
| [`@lezer/go`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/package.json) | Lezer grammar/parser | 1.0.1 | [`a419e05c2a992ffbb53411904ee02dde3e728b37`](https://code.haverbeke.berlin/lezer/go/commit/a419e05c2a992ffbb53411904ee02dde3e728b37) | [`c658cad3644d3119a562e5c57942e6a93d27b10a`](https://code.haverbeke.berlin/lezer/go/commit/c658cad3644d3119a562e5c57942e6a93d27b10a) |
| [`@lezer/highlight`](https://code.haverbeke.berlin/lezer/highlight/src/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5/package.json) | Lezer runtime | 1.2.5 | [`411321ba47cffc8845e79e1a3c773e0bcaf8b5b5`](https://code.haverbeke.berlin/lezer/highlight/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5) | — |
| [`@lezer/html`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/package.json) | Lezer grammar/parser | 1.3.13 | [`36d7e20ef97982ed97e27ab63151326b8ed2ba53`](https://code.haverbeke.berlin/lezer/html/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53) | [`99afdfc52ffec68285751eab356aee6d2befdc8e`](https://code.haverbeke.berlin/lezer/html/commit/99afdfc52ffec68285751eab356aee6d2befdc8e) |
| [`@lezer/java`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/package.json) | Lezer grammar/parser | 1.2.1 | [`76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0`](https://code.haverbeke.berlin/lezer/java/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0) | — |
| [`@lezer/javascript`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/package.json) | Lezer grammar/parser | 1.5.7 | [`779f6a9fbb302df49457a0e8c58bc7ff14b7ee14`](https://code.haverbeke.berlin/lezer/javascript/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14) | — |
| [`@lezer/json`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/package.json) | Lezer grammar/parser | 1.0.3 | [`a48f95d0d403b8b13f14d466216bf017dacd7a34`](https://code.haverbeke.berlin/lezer/json/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34) | [`b7decf937e88580e15feaee1dc30494dacde6e14`](https://code.haverbeke.berlin/lezer/json/commit/b7decf937e88580e15feaee1dc30494dacde6e14) |
| [`@lezer/lezer`](https://code.haverbeke.berlin/lezer/lezer-grammar/src/commit/bd0f0b1b20eaebb680119865400a4b7f5c56602e/package.json) | Lezer grammar/parser | 1.1.3 | [`bd0f0b1b20eaebb680119865400a4b7f5c56602e`](https://code.haverbeke.berlin/lezer/lezer-grammar/commit/bd0f0b1b20eaebb680119865400a4b7f5c56602e) | — |
| [`@lezer/lr`](https://code.haverbeke.berlin/lezer/lr/src/commit/df257eb65972a2eefef4c938108c6a0a5363eef5/package.json) | Lezer runtime | 1.4.13 | [`df257eb65972a2eefef4c938108c6a0a5363eef5`](https://code.haverbeke.berlin/lezer/lr/commit/df257eb65972a2eefef4c938108c6a0a5363eef5) | — |
| [`@lezer/markdown`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/package.json) | Lezer grammar/parser | 1.8.2 | [`8d0600bd5aaf3b16c54399c0c19aa833079a9534`](https://code.haverbeke.berlin/lezer/markdown/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534) | — |
| [`@lezer/php`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/package.json) | Lezer grammar/parser | 1.0.6 | [`5222344cf05e15c86d5bd480e2d523e611a30be5`](https://code.haverbeke.berlin/lezer/php/commit/5222344cf05e15c86d5bd480e2d523e611a30be5) | — |
| [`@lezer/python`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/package.json) | Lezer grammar/parser | 1.1.20 | [`411ed29248c897877cec6f81e262057ff869db1d`](https://code.haverbeke.berlin/lezer/python/commit/411ed29248c897877cec6f81e262057ff869db1d) | — |
| [`@lezer/rust`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/package.json) | Lezer grammar/parser | 1.0.3 | [`7ed8aa59756e9e4e159988830bac03878a77dca9`](https://code.haverbeke.berlin/lezer/rust/commit/7ed8aa59756e9e4e159988830bac03878a77dca9) | — |
| [`@lezer/sass`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/package.json) | Lezer grammar/parser | 1.1.0 | [`40ea285acf39d2db4b29c0ddff9f0e7bdeceb471`](https://code.haverbeke.berlin/lezer/sass/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471) | [`917906142bbf37d6eda60d18ea63afdeea8bd1cb`](https://code.haverbeke.berlin/lezer/sass/commit/917906142bbf37d6eda60d18ea63afdeea8bd1cb) |
| [`@lezer/xml`](https://code.haverbeke.berlin/lezer/xml/src/commit/99f043a01c6a034573cafd47f9cf3338744fea5e/package.json) | Lezer grammar/parser | 1.0.6 | [`99f043a01c6a034573cafd47f9cf3338744fea5e`](https://code.haverbeke.berlin/lezer/xml/commit/99f043a01c6a034573cafd47f9cf3338744fea5e) | [`30983b5c8c89ebb34a4c9078b0d03061dbe4b896`](https://code.haverbeke.berlin/lezer/xml/commit/30983b5c8c89ebb34a4c9078b0d03061dbe4b896) |
| [`@lezer/yaml`](https://code.haverbeke.berlin/lezer/yaml/src/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd/package.json) | Lezer grammar/parser | 1.0.4 | [`07f32307efb7d4968b9e560d32bb110a1c7fccfd`](https://code.haverbeke.berlin/lezer/yaml/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd) | [`cca5d04870bcadfb4f93a24b612c1a03dca4a6ad`](https://code.haverbeke.berlin/lezer/yaml/commit/cca5d04870bcadfb4f93a24b612c1a03dca4a6ad) |

### Source and test differences at HEAD

These touched code and test paths need review when refreshing the parity reference. The table compares snapshots and may include source edits that only update comments or links.

| Package | Paths changed between release and HEAD |
| --- | --- |
| `@codemirror/lang-cpp` | `src/cpp.ts` |
| `@codemirror/lang-css` | `src/css.ts` |
| `@codemirror/lang-go` | `src/go.ts` |
| `@codemirror/lang-java` | `src/java.ts` |
| `@codemirror/lang-javascript` | `src/javascript.ts` |
| `@codemirror/lang-lezer` | `src/lezer.ts` |
| `@codemirror/lang-php` | `src/php.ts` |
| `@codemirror/lang-python` | `src/python.ts` |
| `@codemirror/lang-rust` | `src/rust.ts` |
| `@codemirror/lang-sass` | `src/sass.ts` |
| `@codemirror/lang-xml` | `src/xml.ts` |
| `@codemirror/lang-yaml` | `src/yaml.ts` |
| `codemirror` | `src/codemirror.ts` |
| `@codemirror/view` | `src/domobserver.ts`, `src/input.ts`, `src/theme.ts` |
| `@codemirror/lsp-client` | `src/completion.ts` |
| `@lezer/generator` | `test/test-parse.ts` |
| `@lezer/go` | `src/go.grammar`, `test/declarations.txt` |
| `@lezer/html` | `test/tags.txt` |

## Appendix B — complete direct dependency graph

Each row is an adjacency list. The arrow runs from the row's package to every named runtime dependency. Ranges are the release-manifest constraints, and Appendix A gives the exact package versions used for the official CodeMirror and Lezer nodes in the verification install. Column three shows explicit Lezer development dependencies. The following supplemental edges cover workspace tooling and grammar generation.

| Package | Runtime edges | Explicit Lezer development edges |
| --- | --- | --- |
| `@codemirror/lang-angular` | `@codemirror/lang-html ^6.0.0`, `@codemirror/lang-javascript ^6.1.2`, `@codemirror/language ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.3.3` | — |
| `@codemirror/lang-cpp` | `@codemirror/language ^6.0.0`, `@lezer/cpp ^1.0.0` | — |
| `@codemirror/lang-css` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.0.2`, `@lezer/css ^1.1.7` | — |
| `codemirror/lang-example` | `@codemirror/language ^6.0.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@codemirror/lang-go` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/language ^6.6.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.0.0`, `@lezer/go ^1.0.0` | — |
| `@codemirror/lang-html` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/lang-css ^6.0.0`, `@codemirror/lang-javascript ^6.0.0`, `@codemirror/language ^6.4.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.17.0`, `@lezer/common ^1.0.0`, `@lezer/css ^1.1.0`, `@lezer/html ^1.3.12` | — |
| `@codemirror/lang-java` | `@codemirror/language ^6.0.0`, `@lezer/java ^1.0.0` | — |
| `@codemirror/lang-javascript` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/language ^6.6.0`, `@codemirror/lint ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.17.0`, `@lezer/common ^1.0.0`, `@lezer/javascript ^1.0.0` | `@lezer/lr ^1.0.0` |
| `@codemirror/lang-jinja` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/lang-html ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.2.0`, `@lezer/lr ^1.4.0` | `@lezer/generator ^1.7.0` |
| `@codemirror/lang-json` | `@codemirror/language ^6.0.0`, `@lezer/json ^1.0.0` | — |
| `@codemirror/lang-less` | `@codemirror/lang-css ^6.2.0`, `@codemirror/language ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | — |
| `@codemirror/lang-lezer` | `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.0.0`, `@lezer/lezer ^1.0.0` | — |
| `@codemirror/lang-liquid` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/lang-html ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.0.0`, `@lezer/common ^1.0.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.3.1` | — |
| `@codemirror/lang-markdown` | `@codemirror/autocomplete ^6.7.1`, `@codemirror/lang-html ^6.0.0`, `@codemirror/language ^6.3.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.0.0`, `@lezer/common ^1.2.1`, `@lezer/markdown ^1.0.0` | — |
| `@codemirror/lang-php` | `@codemirror/lang-html ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.0.0`, `@lezer/php ^1.0.0` | — |
| `@codemirror/lang-python` | `@codemirror/autocomplete ^6.3.2`, `@codemirror/language ^6.8.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.2.1`, `@lezer/python ^1.1.4` | — |
| `@codemirror/lang-rust` | `@codemirror/language ^6.0.0`, `@lezer/rust ^1.0.0` | — |
| `@codemirror/lang-sass` | `@codemirror/lang-css ^6.2.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.0.2`, `@lezer/sass ^1.0.0` | — |
| `@codemirror/lang-sql` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | — |
| `@codemirror/lang-vue` | `@codemirror/lang-html ^6.0.0`, `@codemirror/lang-javascript ^6.1.2`, `@codemirror/language ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.3.1` | — |
| `@codemirror/lang-wast` | `@codemirror/language ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | — |
| `@codemirror/lang-xml` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/language ^6.4.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.0.0`, `@lezer/common ^1.0.0`, `@lezer/xml ^1.0.0` | — |
| `@codemirror/lang-yaml` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@lezer/common ^1.2.0`, `@lezer/highlight ^1.2.0`, `@lezer/lr ^1.0.0`, `@lezer/yaml ^1.0.0` | — |
| `codemirror` | `@codemirror/autocomplete ^6.0.0`, `@codemirror/commands ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/lint ^6.0.0`, `@codemirror/search ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.0.0` | — |
| `@codemirror/language-data` | `@codemirror/lang-angular ^0.1.0`, `@codemirror/lang-cpp ^6.0.0`, `@codemirror/lang-css ^6.0.0`, `@codemirror/lang-go ^6.0.0`, `@codemirror/lang-html ^6.0.0`, `@codemirror/lang-java ^6.0.0`, `@codemirror/lang-javascript ^6.0.0`, `@codemirror/lang-jinja ^6.0.0`, `@codemirror/lang-json ^6.0.0`, `@codemirror/lang-less ^6.0.0`, `@codemirror/lang-liquid ^6.0.0`, `@codemirror/lang-markdown ^6.0.0`, `@codemirror/lang-php ^6.0.0`, `@codemirror/lang-python ^6.0.0`, `@codemirror/lang-rust ^6.0.0`, `@codemirror/lang-sass ^6.0.0`, `@codemirror/lang-sql ^6.0.0`, `@codemirror/lang-vue ^0.1.1`, `@codemirror/lang-wast ^6.0.0`, `@codemirror/lang-xml ^6.0.0`, `@codemirror/lang-yaml ^6.0.0`, `@codemirror/language ^6.0.0`, `@codemirror/legacy-modes ^6.4.0` | — |
| `@codemirror/legacy-modes` | `@codemirror/streamparser ^6.0.0` | — |
| `@codemirror/theme-one-dark` | `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.0.0`, `@lezer/highlight ^1.0.0` | — |
| `@codemirror/state` | `@marijn/find-cluster-break ^1.0.0` | — |
| `@codemirror/view` | `@codemirror/state ^6.7.0`, `crelt ^1.0.6`, `style-mod ^4.1.0`, `w3c-keyname ^2.2.4` | — |
| `@codemirror/commands` | `@codemirror/language ^6.0.0`, `@codemirror/state ^6.7.0`, `@codemirror/view ^6.27.0`, `@lezer/common ^1.1.0` | — |
| `@codemirror/search` | `@codemirror/state ^6.0.0`, `@codemirror/view ^6.37.0`, `crelt ^1.0.5` | — |
| `@codemirror/language` | `@codemirror/state ^6.0.0`, `@codemirror/streamparser ^6.0.0`, `@codemirror/view ^6.23.0`, `@lezer/common ^1.5.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0`, `style-mod ^4.0.0` | `@lezer/javascript ^1.0.0` |
| `@codemirror/autocomplete` | `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.17.0`, `@lezer/common ^1.0.0` | — |
| `@codemirror/lint` | `@codemirror/state ^6.0.0`, `@codemirror/view ^6.42.0`, `crelt ^1.0.5` | — |
| `@codemirror/merge` | `@codemirror/language ^6.0.0`, `@codemirror/state ^6.0.0`, `@codemirror/view ^6.17.0`, `@lezer/highlight ^1.0.0`, `style-mod ^4.1.0` | — |
| `@codemirror/collab` | `@codemirror/state ^6.0.0` | — |
| `@codemirror/lsp-client` | `@codemirror/autocomplete ^6.20.0`, `@codemirror/language ^6.11.0`, `@codemirror/lint ^6.8.5`, `@codemirror/state ^6.5.2`, `@codemirror/view ^6.37.0`, `@lezer/highlight ^1.2.1`, `marked ^15.0.12`, `vscode-languageserver-protocol ^3.17.5` | — |
| `@codemirror/streamparser` | — | — |
| `codemirror/dev` | — | — |
| `@lezer/common` | — | — |
| `@lezer/cpp` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/css` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.3.0` | `@lezer/generator ^1.8.0` |
| `@lezer/generator` | `@lezer/common ^1.1.0`, `@lezer/lr ^1.3.0` | — |
| `@lezer/go` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.3.0` | `@lezer/generator ^1.7.0` |
| `@lezer/highlight` | `@lezer/common ^1.3.0` | — |
| `@lezer/html` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0`, `@lezer/javascript ^1.0.0` |
| `@lezer/java` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/javascript` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.1.3`, `@lezer/lr ^1.3.0` | `@lezer/generator ^1.7.0` |
| `@lezer/json` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/lezer` | `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/lr` | `@lezer/common ^1.0.0` | — |
| `@lezer/markdown` | `@lezer/common ^1.5.0`, `@lezer/highlight ^1.0.0` | `@lezer/html ^1.0.0` |
| `@lezer/php` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.1.0` | `@lezer/generator ^1.2.2` |
| `@lezer/python` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/rust` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/sass` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/xml` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.0.0` | `@lezer/generator ^1.0.0` |
| `@lezer/yaml` | `@lezer/common ^1.2.0`, `@lezer/highlight ^1.0.0`, `@lezer/lr ^1.4.0` | `@lezer/generator ^1.0.0` |

- `@codemirror/buildhelper@1.0.2` has tooling edges to `@lezer/generator ^1.0.0`, `@marijn/testtool ^0.1.3` and `@marijn/buildtool ^1.0.0`. [Buildhelper manifest at d41a321d79df0fc0615354aac7d118cfbe026219](https://code.haverbeke.berlin/codemirror/buildhelper/src/commit/d41a321d79df0fc0615354aac7d118cfbe026219/package.json)
- CodeMirror grammar-generation paths with their build edge through `buildhelper → generator` are `@codemirror/lang-angular/src/angular.grammar`, `@codemirror/lang-jinja/src/jinja.grammar`, `@codemirror/lang-less/src/less.grammar`, `@codemirror/lang-liquid/src/liquid.grammar`, `@codemirror/lang-sql/src/sql.grammar`, `@codemirror/lang-vue/src/vue.grammar`, `@codemirror/lang-wast/src/wast.grammar`, `@codemirror/lang-yaml/src/frontmatter.grammar`.
- Catalog edges are lazy loaders to the modern adapters declared by `language-data` and to the specific legacy module/variant choices recorded in Appendix C. Typical work for this dependency graph moves from `common` to `lr` and `highlight`, then to grammar implementations and adapter integration.

## Appendix C — complete catalog and legacy export inventories

Entries with legacy loaders and the legacy export table are historical
upstream reference. The modern loader rows document the supported catalog.

The catalog table preserves source order. Its aliases reflect the runtime normalization and include the lowercased display name. A loader's target shows the upstream function or legacy variant. A filename regex has priority over an extension match.

| # | Catalog entry | Loader target | Runtime aliases | Extensions | Filename regex |
| --- | --- | --- | --- | --- | --- |
| 1 | C | `lang-cpp / m.cpp()` | `c` | `c`, `h`, `ino` | — |
| 2 | C++ | `lang-cpp / m.cpp()` | `cpp`, `c++` | `cpp`, `c++`, `cc`, `cxx`, `hpp`, `h++`, `hh`, `hxx` | — |
| 3 | CQL | `lang-sql / Cassandra` | `cassandra`, `cql` | `cql` | — |
| 4 | CSS | `lang-css / m.css()` | `css` | `css` | — |
| 5 | Go | `lang-go / m.go()` | `go` | `go` | — |
| 6 | HTML | `lang-html / m.html()` | `xhtml`, `html` | `html`, `htm`, `handlebars`, `hbs` | — |
| 7 | Java | `lang-java / m.java()` | `java` | `java` | — |
| 8 | JavaScript | `lang-javascript / m.javascript()` | `ecmascript`, `js`, `node`, `javascript` | `js`, `mjs`, `cjs` | — |
| 9 | Jinja | `lang-jinja / m.jinja()` | `jinja` | `j2`, `jinja`, `jinja2` | — |
| 10 | JSON | `lang-json / m.json()` | `json5`, `json` | `json`, `map` | — |
| 11 | JSX | `lang-javascript / m.javascript({jsx: true})` | `jsx` | `jsx` | — |
| 12 | LESS | `lang-less / m.less()` | `less` | `less` | — |
| 13 | Liquid | `lang-liquid / m.liquid()` | `liquid` | `liquid` | — |
| 14 | MariaDB SQL | `lang-sql / MariaSQL` | `mariadb sql` | — | — |
| 15 | Markdown | `lang-markdown / m.markdown()` | `markdown` | `md`, `markdown`, `mkd` | — |
| 16 | MS SQL | `lang-sql / MSSQL` | `ms sql` | — | — |
| 17 | MySQL | `lang-sql / MySQL` | `mysql` | — | — |
| 18 | PHP | `lang-php / m.php()` | `php` | `php`, `php3`, `php4`, `php5`, `php7`, `phtml` | — |
| 19 | PLSQL | `lang-sql / PLSQL` | `plsql` | `pls` | — |
| 20 | PostgreSQL | `lang-sql / PostgreSQL` | `postgresql` | — | — |
| 21 | Python | `lang-python / m.python()` | `python` | `BUILD`, `bzl`, `py`, `pyw` | `/^(BUCK\|BUILD)$/` |
| 22 | Rust | `lang-rust / m.rust()` | `rust` | `rs` | — |
| 23 | Sass | `lang-sass / m.sass({indented: true})` | `sass` | `sass` | — |
| 24 | SCSS | `lang-sass / m.sass()` | `scss` | `scss` | — |
| 25 | SQL | `lang-sql / StandardSQL` | `sql` | `sql` | — |
| 26 | SQLite | `lang-sql / SQLite` | `sqlite` | — | — |
| 27 | TSX | `lang-javascript / m.javascript({jsx: true, typescript: true})` | `tsx` | `tsx` | — |
| 28 | TypeScript | `lang-javascript / m.javascript({typescript: true})` | `ts`, `typescript` | `ts`, `mts`, `cts` | — |
| 29 | WebAssembly | `lang-wast / m.wast()` | `webassembly` | `wat`, `wast` | — |
| 30 | XML | `lang-xml / m.xml()` | `rss`, `wsdl`, `xsd`, `xml` | `xml`, `xsl`, `xsd`, `svg` | — |
| 31 | YAML | `lang-yaml / m.yaml()` | `yml`, `yaml` | `yaml`, `yml` | — |
| 32 | APL | `legacy-modes/mode/apl / legacy(m.apl)` | `apl` | `dyalog`, `apl` | — |
| 33 | PGP | `legacy-modes/mode/asciiarmor / legacy(m.asciiArmor)` | `asciiarmor`, `pgp` | `asc`, `pgp`, `sig` | — |
| 34 | ASN.1 | `legacy-modes/mode/asn1 / legacy(m.asn1({}))` | `asn.1` | `asn`, `asn1` | — |
| 35 | Asterisk | `legacy-modes/mode/asterisk / legacy(m.asterisk)` | `asterisk` | — | `/^extensions\.conf$/i` |
| 36 | Brainfuck | `legacy-modes/mode/brainfuck / legacy(m.brainfuck)` | `brainfuck` | `b`, `bf` | — |
| 37 | Cobol | `legacy-modes/mode/cobol / legacy(m.cobol)` | `cobol` | `cob`, `cpy` | — |
| 38 | C# | `legacy-modes/mode/clike / legacy(m.csharp)` | `csharp`, `cs`, `c#` | `cs` | — |
| 39 | Clojure | `legacy-modes/mode/clojure / legacy(m.clojure)` | `clojure` | `clj`, `cljc`, `cljx` | — |
| 40 | ClojureScript | `legacy-modes/mode/clojure / legacy(m.clojure)` | `clojurescript` | `cljs` | — |
| 41 | Closure Stylesheets (GSS) | `legacy-modes/mode/css / legacy(m.gss)` | `closure stylesheets (gss)` | `gss` | — |
| 42 | CMake | `legacy-modes/mode/cmake / legacy(m.cmake)` | `cmake` | `cmake`, `cmake.in` | `/^CMakeLists\.txt$/` |
| 43 | CoffeeScript | `legacy-modes/mode/coffeescript / legacy(m.coffeeScript)` | `coffee`, `coffee-script`, `coffeescript` | `coffee` | — |
| 44 | Common Lisp | `legacy-modes/mode/commonlisp / legacy(m.commonLisp)` | `lisp`, `common lisp` | `cl`, `lisp`, `el` | — |
| 45 | Cypher | `legacy-modes/mode/cypher / legacy(m.cypher)` | `cypher` | `cyp`, `cypher` | — |
| 46 | Cython | `legacy-modes/mode/python / legacy(m.cython)` | `cython` | `pyx`, `pxd`, `pxi` | — |
| 47 | Crystal | `legacy-modes/mode/crystal / legacy(m.crystal)` | `crystal` | `cr` | — |
| 48 | D | `legacy-modes/mode/d / legacy(m.d)` | `d` | `d` | — |
| 49 | Dart | `legacy-modes/mode/clike / legacy(m.dart)` | `dart` | `dart` | — |
| 50 | diff | `legacy-modes/mode/diff / legacy(m.diff)` | `diff` | `diff`, `patch` | — |
| 51 | Dockerfile | `legacy-modes/mode/dockerfile / legacy(m.dockerFile)` | `dockerfile` | — | `/^Dockerfile$/` |
| 52 | DTD | `legacy-modes/mode/dtd / legacy(m.dtd)` | `dtd` | `dtd` | — |
| 53 | Dylan | `legacy-modes/mode/dylan / legacy(m.dylan)` | `dylan` | `dylan`, `dyl`, `intr` | — |
| 54 | EBNF | `legacy-modes/mode/ebnf / legacy(m.ebnf)` | `ebnf` | — | — |
| 55 | ECL | `legacy-modes/mode/ecl / legacy(m.ecl)` | `ecl` | `ecl` | — |
| 56 | edn | `legacy-modes/mode/clojure / legacy(m.clojure)` | `edn` | `edn` | — |
| 57 | Eiffel | `legacy-modes/mode/eiffel / legacy(m.eiffel)` | `eiffel` | `e` | — |
| 58 | Elm | `legacy-modes/mode/elm / legacy(m.elm)` | `elm` | `elm` | — |
| 59 | Erlang | `legacy-modes/mode/erlang / legacy(m.erlang)` | `erlang` | `erl` | — |
| 60 | Esper | `legacy-modes/mode/sql / legacy(m.esper)` | `esper` | — | — |
| 61 | Factor | `legacy-modes/mode/factor / legacy(m.factor)` | `factor` | `factor` | — |
| 62 | FCL | `legacy-modes/mode/fcl / legacy(m.fcl)` | `fcl` | — | — |
| 63 | Forth | `legacy-modes/mode/forth / legacy(m.forth)` | `forth` | `forth`, `fth`, `4th` | — |
| 64 | Fortran | `legacy-modes/mode/fortran / legacy(m.fortran)` | `fortran` | `f`, `for`, `f77`, `f90`, `f95` | — |
| 65 | F# | `legacy-modes/mode/mllike / legacy(m.fSharp)` | `fsharp`, `f#` | `fs` | — |
| 66 | Gas | `legacy-modes/mode/gas / legacy(m.gas)` | `gas` | `s` | — |
| 67 | Gherkin | `legacy-modes/mode/gherkin / legacy(m.gherkin)` | `gherkin` | `feature` | — |
| 68 | Groovy | `legacy-modes/mode/groovy / legacy(m.groovy)` | `groovy` | `groovy`, `gradle` | `/^Jenkinsfile$/` |
| 69 | Haskell | `legacy-modes/mode/haskell / legacy(m.haskell)` | `haskell` | `hs` | — |
| 70 | Haxe | `legacy-modes/mode/haxe / legacy(m.haxe)` | `haxe` | `hx` | — |
| 71 | HXML | `legacy-modes/mode/haxe / legacy(m.hxml)` | `hxml` | `hxml` | — |
| 72 | HTTP | `legacy-modes/mode/http / legacy(m.http)` | `http` | — | — |
| 73 | IDL | `legacy-modes/mode/idl / legacy(m.idl)` | `idl` | `pro` | — |
| 74 | JSON-LD | `legacy-modes/mode/javascript / legacy(m.jsonld)` | `jsonld`, `json-ld` | `jsonld` | — |
| 75 | Julia | `legacy-modes/mode/julia / legacy(m.julia)` | `julia` | `jl` | — |
| 76 | Kotlin | `legacy-modes/mode/clike / legacy(m.kotlin)` | `kotlin` | `kt`, `kts` | — |
| 77 | LiveScript | `legacy-modes/mode/livescript / legacy(m.liveScript)` | `ls`, `livescript` | `ls` | — |
| 78 | Lua | `legacy-modes/mode/lua / legacy(m.lua)` | `lua` | `lua` | — |
| 79 | mIRC | `legacy-modes/mode/mirc / legacy(m.mirc)` | `mirc` | `mrc` | — |
| 80 | Mathematica | `legacy-modes/mode/mathematica / legacy(m.mathematica)` | `mathematica` | `m`, `nb`, `wl`, `wls` | — |
| 81 | Modelica | `legacy-modes/mode/modelica / legacy(m.modelica)` | `modelica` | `mo` | — |
| 82 | MUMPS | `legacy-modes/mode/mumps / legacy(m.mumps)` | `mumps` | `mps` | — |
| 83 | Mbox | `legacy-modes/mode/mbox / legacy(m.mbox)` | `mbox` | `mbox` | — |
| 84 | Nginx | `legacy-modes/mode/nginx / legacy(m.nginx)` | `nginx` | — | `/nginx.*\.conf$/i` |
| 85 | NSIS | `legacy-modes/mode/nsis / legacy(m.nsis)` | `nsis` | `nsh`, `nsi` | — |
| 86 | NTriples | `legacy-modes/mode/ntriples / legacy(m.ntriples)` | `ntriples` | `nt`, `nq` | — |
| 87 | Objective-C | `legacy-modes/mode/clike / legacy(m.objectiveC)` | `objective-c`, `objc`, `objective-c` | `m` | — |
| 88 | Objective-C++ | `legacy-modes/mode/clike / legacy(m.objectiveCpp)` | `objective-c++`, `objc++`, `objective-c++` | `mm` | — |
| 89 | OCaml | `legacy-modes/mode/mllike / legacy(m.oCaml)` | `ocaml` | `ml`, `mli`, `mll`, `mly` | — |
| 90 | Octave | `legacy-modes/mode/octave / legacy(m.octave)` | `octave` | `m` | — |
| 91 | Oz | `legacy-modes/mode/oz / legacy(m.oz)` | `oz` | `oz` | — |
| 92 | Pascal | `legacy-modes/mode/pascal / legacy(m.pascal)` | `pascal` | `p`, `pas` | — |
| 93 | Perl | `legacy-modes/mode/perl / legacy(m.perl)` | `perl` | `pl`, `pm` | — |
| 94 | Pig | `legacy-modes/mode/pig / legacy(m.pig)` | `pig` | `pig` | — |
| 95 | PowerShell | `legacy-modes/mode/powershell / legacy(m.powerShell)` | `powershell` | `ps1`, `psd1`, `psm1` | — |
| 96 | Properties files | `legacy-modes/mode/properties / legacy(m.properties)` | `ini`, `properties`, `properties files` | `properties`, `ini`, `in` | — |
| 97 | ProtoBuf | `legacy-modes/mode/protobuf / legacy(m.protobuf)` | `protobuf` | `proto` | — |
| 98 | Pug | `legacy-modes/mode/pug / legacy(m.pug)` | `jade`, `pug` | `pug`, `jade` | — |
| 99 | Puppet | `legacy-modes/mode/puppet / legacy(m.puppet)` | `puppet` | `pp` | — |
| 100 | Q | `legacy-modes/mode/q / legacy(m.q)` | `q` | `q` | — |
| 101 | R | `legacy-modes/mode/r / legacy(m.r)` | `rscript`, `r` | `r`, `R` | — |
| 102 | RPM Changes | `legacy-modes/mode/rpm / legacy(m.rpmChanges)` | `rpm changes` | — | — |
| 103 | RPM Spec | `legacy-modes/mode/rpm / legacy(m.rpmSpec)` | `rpm spec` | `spec` | — |
| 104 | Ruby | `legacy-modes/mode/ruby / legacy(m.ruby)` | `jruby`, `macruby`, `rake`, `rb`, `rbx`, `ruby` | `rb` | `/^(Gemfile\|Rakefile)$/` |
| 105 | SAS | `legacy-modes/mode/sas / legacy(m.sas)` | `sas` | `sas` | — |
| 106 | Scala | `legacy-modes/mode/clike / legacy(m.scala)` | `scala` | `scala` | — |
| 107 | Scheme | `legacy-modes/mode/scheme / legacy(m.scheme)` | `scheme` | `scm`, `ss` | — |
| 108 | Shell | `legacy-modes/mode/shell / legacy(m.shell)` | `bash`, `sh`, `zsh`, `shell` | `sh`, `ksh`, `bash` | `/^PKGBUILD$/` |
| 109 | Sieve | `legacy-modes/mode/sieve / legacy(m.sieve)` | `sieve` | `siv`, `sieve` | — |
| 110 | Smalltalk | `legacy-modes/mode/smalltalk / legacy(m.smalltalk)` | `smalltalk` | `st` | — |
| 111 | Solr | `legacy-modes/mode/solr / legacy(m.solr)` | `solr` | — | — |
| 112 | SML | `legacy-modes/mode/mllike / legacy(m.sml)` | `sml` | `sml`, `sig`, `fun`, `smackspec` | — |
| 113 | SPARQL | `legacy-modes/mode/sparql / legacy(m.sparql)` | `sparul`, `sparql` | `rq`, `sparql` | — |
| 114 | Spreadsheet | `legacy-modes/mode/spreadsheet / legacy(m.spreadsheet)` | `excel`, `formula`, `spreadsheet` | — | — |
| 115 | Squirrel | `legacy-modes/mode/clike / legacy(m.squirrel)` | `squirrel` | `nut` | — |
| 116 | Stylus | `legacy-modes/mode/stylus / legacy(m.stylus)` | `stylus` | `styl` | — |
| 117 | Swift | `legacy-modes/mode/swift / legacy(m.swift)` | `swift` | `swift` | — |
| 118 | sTeX | `legacy-modes/mode/stex / legacy(m.stex)` | `stex` | — | — |
| 119 | LaTeX | `legacy-modes/mode/stex / legacy(m.stex)` | `tex`, `latex` | `text`, `ltx`, `tex` | — |
| 120 | SystemVerilog | `legacy-modes/mode/verilog / legacy(m.verilog)` | `systemverilog` | `v`, `sv`, `svh` | — |
| 121 | Tcl | `legacy-modes/mode/tcl / legacy(m.tcl)` | `tcl` | `tcl` | — |
| 122 | Textile | `legacy-modes/mode/textile / legacy(m.textile)` | `textile` | `textile` | — |
| 123 | TiddlyWiki | `legacy-modes/mode/tiddlywiki / legacy(m.tiddlyWiki)` | `tiddlywiki` | — | — |
| 124 | Tiki wiki | `legacy-modes/mode/tiki / legacy(m.tiki)` | `tiki wiki` | — | — |
| 125 | TOML | `legacy-modes/mode/toml / legacy(m.toml)` | `toml` | `toml` | — |
| 126 | Troff | `legacy-modes/mode/troff / legacy(m.troff)` | `troff` | `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9` | — |
| 127 | TTCN | `legacy-modes/mode/ttcn / legacy(m.ttcn)` | `ttcn` | `ttcn`, `ttcn3`, `ttcnpp` | — |
| 128 | TTCN_CFG | `legacy-modes/mode/ttcn-cfg / legacy(m.ttcnCfg)` | `ttcn_cfg` | `cfg` | — |
| 129 | Turtle | `legacy-modes/mode/turtle / legacy(m.turtle)` | `turtle` | `ttl` | — |
| 130 | Web IDL | `legacy-modes/mode/webidl / legacy(m.webIDL)` | `web idl` | `webidl` | — |
| 131 | VB.NET | `legacy-modes/mode/vb / legacy(m.vb)` | `vb.net` | `vb` | — |
| 132 | VBScript | `legacy-modes/mode/vbscript / legacy(m.vbScript)` | `vbscript` | `vbs` | — |
| 133 | Velocity | `legacy-modes/mode/velocity / legacy(m.velocity)` | `velocity` | `vtl` | — |
| 134 | Verilog | `legacy-modes/mode/verilog / legacy(m.verilog)` | `verilog` | `v` | — |
| 135 | VHDL | `legacy-modes/mode/vhdl / legacy(m.vhdl)` | `vhdl` | `vhd`, `vhdl` | — |
| 136 | XQuery | `legacy-modes/mode/xquery / legacy(m.xQuery)` | `xquery` | `xy`, `xquery`, `xq`, `xqm`, `xqy` | — |
| 137 | Yacas | `legacy-modes/mode/yacas / legacy(m.yacas)` | `yacas` | `ys` | — |
| 138 | Z80 | `legacy-modes/mode/z80 / legacy(m.z80)` | `z80` | `z80` | — |
| 139 | MscGen | `legacy-modes/mode/mscgen / legacy(m.mscgen)` | `mscgen` | `mscgen`, `mscin`, `msc` | — |
| 140 | Xù | `legacy-modes/mode/mscgen / legacy(m.xu)` | `xù` | `xu` | — |
| 141 | MsGenny | `legacy-modes/mode/mscgen / legacy(m.msgenny)` | `msgenny` | `msgenny` | — |
| 142 | Vue | `lang-vue / m.vue()` | `vue` | `vue` | — |
| 143 | Angular Template | `lang-angular / m.angular()` | `angular template` | — | — |

### Legacy mode subpaths and runtime exports

Direct imports outside the registry remain part of the package API. Even some of the registered modules contain additional exports. The links point to the released implementation files.

| Public subpath | Runtime exports | Module used by the default catalog |
| --- | --- | --- |
| [`mode/apl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/apl.js) | `apl` | Yes |
| [`mode/asciiarmor.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/asciiarmor.js) | `asciiArmor` | Yes |
| [`mode/asn1.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/asn1.js) | `asn1` | Yes |
| [`mode/asterisk.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/asterisk.js) | `asterisk` | Yes |
| [`mode/brainfuck.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/brainfuck.js) | `brainfuck` | Yes |
| [`mode/clike.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/clike.js) | `c`, `ceylon`, `clike`, `cpp`, `csharp`, `dart`, `java`, `kotlin`, `nesC`, `objectiveC`, `objectiveCpp`, `scala`, `shader`, `squirrel` | Yes |
| [`mode/clojure.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/clojure.js) | `clojure` | Yes |
| [`mode/cmake.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/cmake.js) | `cmake` | Yes |
| [`mode/cobol.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/cobol.js) | `cobol` | Yes |
| [`mode/coffeescript.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/coffeescript.js) | `coffeeScript` | Yes |
| [`mode/commonlisp.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/commonlisp.js) | `commonLisp` | Yes |
| [`mode/crystal.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/crystal.js) | `crystal` | Yes |
| [`mode/css.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/css.js) | `css`, `gss`, `keywords`, `less`, `mkCSS`, `sCSS` | Yes |
| [`mode/cypher.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/cypher.js) | `cypher` | Yes |
| [`mode/d.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/d.js) | `d` | Yes |
| [`mode/diff.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/diff.js) | `diff` | Yes |
| [`mode/dockerfile.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/dockerfile.js) | `dockerFile` | Yes |
| [`mode/dtd.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/dtd.js) | `dtd` | Yes |
| [`mode/dylan.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/dylan.js) | `dylan` | Yes |
| [`mode/ebnf.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/ebnf.js) | `ebnf` | Yes |
| [`mode/ecl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/ecl.js) | `ecl` | Yes |
| [`mode/eiffel.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/eiffel.js) | `eiffel` | Yes |
| [`mode/elm.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/elm.js) | `elm` | Yes |
| [`mode/erlang.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/erlang.js) | `erlang` | Yes |
| [`mode/factor.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/factor.js) | `factor` | Yes |
| [`mode/fcl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/fcl.js) | `fcl` | Yes |
| [`mode/forth.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/forth.js) | `forth` | Yes |
| [`mode/fortran.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/fortran.js) | `fortran` | Yes |
| [`mode/gas.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/gas.js) | `gas`, `gasArm` | Yes |
| [`mode/gherkin.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/gherkin.js) | `gherkin` | Yes |
| [`mode/go.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/go.js) | `go` | No |
| [`mode/groovy.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/groovy.js) | `groovy` | Yes |
| [`mode/haskell.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/haskell.js) | `haskell` | Yes |
| [`mode/haxe.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/haxe.js) | `haxe`, `hxml` | Yes |
| [`mode/http.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/http.js) | `http` | Yes |
| [`mode/idl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/idl.js) | `idl` | Yes |
| [`mode/javascript.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/javascript.js) | `javascript`, `json`, `jsonld`, `typescript` | Yes |
| [`mode/jinja2.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/jinja2.js) | `jinja2` | No |
| [`mode/julia.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/julia.js) | `julia` | Yes |
| [`mode/livescript.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/livescript.js) | `liveScript` | Yes |
| [`mode/lua.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/lua.js) | `lua` | Yes |
| [`mode/mathematica.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/mathematica.js) | `mathematica` | Yes |
| [`mode/mbox.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/mbox.js) | `mbox` | Yes |
| [`mode/mirc.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/mirc.js) | `mirc` | Yes |
| [`mode/mllike.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/mllike.js) | `fSharp`, `oCaml`, `sml` | Yes |
| [`mode/modelica.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/modelica.js) | `modelica` | Yes |
| [`mode/mscgen.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/mscgen.js) | `mscgen`, `msgenny`, `xu` | Yes |
| [`mode/mumps.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/mumps.js) | `mumps` | Yes |
| [`mode/nginx.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/nginx.js) | `nginx` | Yes |
| [`mode/nsis.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/nsis.js) | `nsis` | Yes |
| [`mode/ntriples.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/ntriples.js) | `ntriples` | Yes |
| [`mode/octave.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/octave.js) | `octave` | Yes |
| [`mode/oz.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/oz.js) | `oz` | Yes |
| [`mode/pascal.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/pascal.js) | `pascal` | Yes |
| [`mode/pegjs.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/pegjs.js) | `pegjs` | No |
| [`mode/perl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/perl.js) | `perl` | Yes |
| [`mode/pig.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/pig.js) | `pig` | Yes |
| [`mode/powershell.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/powershell.js) | `powerShell` | Yes |
| [`mode/properties.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/properties.js) | `properties` | Yes |
| [`mode/protobuf.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/protobuf.js) | `protobuf` | Yes |
| [`mode/pug.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/pug.js) | `pug` | Yes |
| [`mode/puppet.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/puppet.js) | `puppet` | Yes |
| [`mode/python.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/python.js) | `cython`, `mkPython`, `python` | Yes |
| [`mode/q.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/q.js) | `q` | Yes |
| [`mode/r.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/r.js) | `r` | Yes |
| [`mode/rpm.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/rpm.js) | `rpmChanges`, `rpmSpec` | Yes |
| [`mode/ruby.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/ruby.js) | `ruby` | Yes |
| [`mode/rust.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/rust.js) | `rust` | No |
| [`mode/sas.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/sas.js) | `sas` | Yes |
| [`mode/sass.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/sass.js) | `sass` | No |
| [`mode/scheme.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/scheme.js) | `scheme` | Yes |
| [`mode/shell.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/shell.js) | `shell` | Yes |
| [`mode/sieve.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/sieve.js) | `sieve` | Yes |
| [`mode/simple-mode.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/simple-mode.js) | `simpleMode` | No |
| [`mode/smalltalk.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/smalltalk.js) | `smalltalk` | Yes |
| [`mode/solr.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/solr.js) | `solr` | Yes |
| [`mode/sparql.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/sparql.js) | `sparql` | Yes |
| [`mode/spreadsheet.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/spreadsheet.js) | `spreadsheet` | Yes |
| [`mode/sql.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/sql.js) | `cassandra`, `esper`, `gpSQL`, `gql`, `hive`, `mariaDB`, `msSQL`, `mySQL`, `pgSQL`, `plSQL`, `sparkSQL`, `sql`, `sqlite`, `standardSQL` | Yes |
| [`mode/stex.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/stex.js) | `stex`, `stexMath` | Yes |
| [`mode/stylus.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/stylus.js) | `stylus` | Yes |
| [`mode/swift.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/swift.js) | `swift` | Yes |
| [`mode/tcl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/tcl.js) | `tcl` | Yes |
| [`mode/textile.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/textile.js) | `textile` | Yes |
| [`mode/tiddlywiki.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/tiddlywiki.js) | `tiddlyWiki` | Yes |
| [`mode/tiki.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/tiki.js) | `tiki` | Yes |
| [`mode/toml.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/toml.js) | `toml` | Yes |
| [`mode/troff.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/troff.js) | `troff` | Yes |
| [`mode/ttcn.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/ttcn.js) | `ttcn` | Yes |
| [`mode/ttcn-cfg.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/ttcn-cfg.js) | `ttcnCfg` | Yes |
| [`mode/turtle.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/turtle.js) | `turtle` | Yes |
| [`mode/vb.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/vb.js) | `vb` | Yes |
| [`mode/vbscript.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/vbscript.js) | `vbScript`, `vbScriptASP` | Yes |
| [`mode/velocity.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/velocity.js) | `velocity` | Yes |
| [`mode/verilog.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/verilog.js) | `tlv`, `verilog` | Yes |
| [`mode/vhdl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/vhdl.js) | `vhdl` | Yes |
| [`mode/wast.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/wast.js) | `wast` | No |
| [`mode/webidl.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/webidl.js) | `webIDL` | Yes |
| [`mode/xml.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/xml.js) | `html`, `mkXML`, `xml` | No |
| [`mode/xquery.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/xquery.js) | `xQuery` | Yes |
| [`mode/yacas.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/yacas.js) | `yacas` | Yes |
| [`mode/yaml.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/yaml.js) | `yaml` | No |
| [`mode/z80.js`](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/z80.js) | `ez80`, `z80` | Yes |

## Appendix D — all tracked suites and fixtures

The inventory links all checked-in `test/` entries, including dynamic fixtures and helpers. A dash indicates an empty inventory at the pinned commit. In the Node result column, failed cases are the seven pinned-oracle disagreements described above. The optional companion `lang-example` template suite and browser or unrelated core cases appear here for traceability.

| Package | Tracked suite, fixture and support paths | Node cases executed |
| --- | --- | --- |
| `@codemirror/lang-angular` | — | — |
| `@codemirror/lang-cpp` | — | — |
| `@codemirror/lang-css` | — | — |
| `codemirror/lang-example` | [`test/cases.txt`](https://code.haverbeke.berlin/codemirror/lang-example/src/commit/dc8b339f9422bade2e08cab549b1e4e7955dd39a/test/cases.txt), [`test/test.js`](https://code.haverbeke.berlin/codemirror/lang-example/src/commit/dc8b339f9422bade2e08cab549b1e4e7955dd39a/test/test.js) | — |
| `@codemirror/lang-go` | [`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-go/src/commit/b6aa0b765989c9bc0924def77fdef2f25be5ca70/test/test-complete.ts) | 13 (0 failed) |
| `@codemirror/lang-html` | [`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-html/src/commit/de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036/test/test-complete.ts) | 17 (0 failed) |
| `@codemirror/lang-java` | — | — |
| `@codemirror/lang-javascript` | [`test/test-indent.ts`](https://code.haverbeke.berlin/codemirror/lang-javascript/src/commit/a202a000e8d3d107d1c340db933d9f09a828308a/test/test-indent.ts), [`test/test-syntax.ts`](https://code.haverbeke.berlin/codemirror/lang-javascript/src/commit/a202a000e8d3d107d1c340db933d9f09a828308a/test/test-syntax.ts) | 22 (0 failed) |
| `@codemirror/lang-jinja` | [`test/examples.txt`](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c/test/examples.txt), [`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c/test/test-complete.ts), [`test/test-syntax.ts`](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c/test/test-syntax.ts) | 37 (0 failed) |
| `@codemirror/lang-json` | — | — |
| `@codemirror/lang-less` | [`test/test-parse-error.ts`](https://code.haverbeke.berlin/codemirror/lang-less/src/commit/a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c/test/test-parse-error.ts) | 21 (0 failed) |
| `@codemirror/lang-lezer` | — | — |
| `@codemirror/lang-liquid` | [`test/test-liquid.ts`](https://code.haverbeke.berlin/codemirror/lang-liquid/src/commit/2afa0e21101505fdf5f433c14c5f757f90115179/test/test-liquid.ts) | 26 (0 failed) |
| `@codemirror/lang-markdown` | [`test/test-commands.ts`](https://code.haverbeke.berlin/codemirror/lang-markdown/src/commit/7c1d1986d689b603d4e65e2b578a008321e764b4/test/test-commands.ts) | 57 (0 failed) |
| `@codemirror/lang-php` | — | — |
| `@codemirror/lang-python` | [`test/test-indent.ts`](https://code.haverbeke.berlin/codemirror/lang-python/src/commit/b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47/test/test-indent.ts) | 16 (0 failed) |
| `@codemirror/lang-rust` | — | — |
| `@codemirror/lang-sass` | — | — |
| `@codemirror/lang-sql` | [`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-sql/src/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a/test/test-complete.ts), [`test/test-tokens.ts`](https://code.haverbeke.berlin/codemirror/lang-sql/src/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a/test/test-tokens.ts) | 56 (0 failed) |
| `@codemirror/lang-vue` | — | — |
| `@codemirror/lang-wast` | — | — |
| `@codemirror/lang-xml` | [`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-xml/src/commit/6fb53b56f59167def8d13f6838113c7f09c70984/test/test-complete.ts) | 17 (0 failed) |
| `@codemirror/lang-yaml` | — | — |
| `codemirror` | — | — |
| `@codemirror/language-data` | — | — |
| `@codemirror/legacy-modes` | — | — |
| `@codemirror/theme-one-dark` | — | — |
| `@codemirror/state` | [`test/test-change.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts), [`test/test-charcategory.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-charcategory.ts), [`test/test-facet.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts), [`test/test-rangeset.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts), [`test/test-selection.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts), [`test/test-state.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts), [`test/test-text.ts`](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts) | — |
| `@codemirror/view` | [`test/tempview.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/tempview.ts), [`test/test-heightmap.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/test-heightmap.ts), [`test/webtest-bidi.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-bidi.ts), [`test/webtest-composition.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-composition.ts), [`test/webtest-coords.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-coords.ts), [`test/webtest-direction.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-direction.ts), [`test/webtest-domchange.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-domchange.ts), [`test/webtest-draw-decoration.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-draw-decoration.ts), [`test/webtest-draw.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-draw.ts), [`test/webtest-events.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-events.ts), [`test/webtest-extension.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-extension.ts), [`test/webtest-hover.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-hover.ts), [`test/webtest-motion.ts`](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-motion.ts) | — |
| `@codemirror/commands` | [`test/state.ts`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/state.ts), [`test/test-commands.ts`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts), [`test/test-comment.ts`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts), [`test/test-history.ts`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts), [`test/webtest-commands.ts`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts) | — |
| `@codemirror/search` | [`test/test-cursor.ts`](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts), [`test/test-query.ts`](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts), [`test/test-selection-match.ts`](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts) | — |
| `@codemirror/language` | [`test/test-fold.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-fold.ts), [`test/test-stream-parser.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts), [`test/test-syntax.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts) | 13 (0 failed) |
| `@codemirror/autocomplete` | [`test/webtest-autocomplete.ts`](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts) | — |
| `@codemirror/lint` | [`test/test-lint.ts`](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/test/test-lint.ts) | — |
| `@codemirror/merge` | [`test/test-chunk.ts`](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/test/test-chunk.ts), [`test/test-diff.ts`](https://code.haverbeke.berlin/codemirror/merge/src/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5/test/test-diff.ts) | — |
| `@codemirror/collab` | [`test/test-collab.ts`](https://code.haverbeke.berlin/codemirror/collab/src/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327/test/test-collab.ts), [`test/test-rebasing-collab.ts`](https://code.haverbeke.berlin/codemirror/collab/src/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327/test/test-rebasing-collab.ts) | — |
| `@codemirror/lsp-client` | [`test/server.ts`](https://code.haverbeke.berlin/codemirror/lsp-client/src/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed/test/server.ts), [`test/webtest-client.ts`](https://code.haverbeke.berlin/codemirror/lsp-client/src/commit/dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed/test/webtest-client.ts) | — |
| `@codemirror/streamparser` | — | — |
| `codemirror/dev` | — | — |
| `@lezer/common` | [`test/test-mix.ts`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/test-mix.ts), [`test/test-tree.ts`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/test-tree.ts), [`test/tsconfig.json`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/tsconfig.json) | 34 (0 failed) |
| `@lezer/cpp` | [`test/ambiguities.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/ambiguities.txt), [`test/cpp20.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/cpp20.txt), [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/declarations.txt), [`test/definitions.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/definitions.txt), [`test/expressions.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/expressions.txt), [`test/microsoft.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/microsoft.txt), [`test/preprocessor.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/preprocessor.txt), [`test/statements.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/statements.txt), [`test/test-cpp.js`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/test-cpp.js), [`test/types.txt`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/types.txt) | 116 (0 failed) |
| `@lezer/css` | [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/css/src/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5/test/declarations.txt), [`test/selector.txt`](https://code.haverbeke.berlin/lezer/css/src/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5/test/selector.txt), [`test/statements.txt`](https://code.haverbeke.berlin/lezer/css/src/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5/test/statements.txt), [`test/test-css.js`](https://code.haverbeke.berlin/lezer/css/src/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5/test/test-css.js) | 52 (0 failed) |
| `@lezer/generator` | [`test/cases/AlternativeTop.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/AlternativeTop.txt), [`test/cases/AnyChar.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/AnyChar.txt), [`test/cases/Astral.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Astral.txt), [`test/cases/AstralRuleName.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/AstralRuleName.txt), [`test/cases/AutoDelimTag.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/AutoDelimTag.txt), [`test/cases/BadGroup.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/BadGroup.txt), [`test/cases/BadPseudoProp.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/BadPseudoProp.txt), [`test/cases/BinaryExpr.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/BinaryExpr.txt), [`test/cases/Conflict.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Conflict.txt), [`test/cases/ConflictingTopName.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ConflictingTopName.txt), [`test/cases/Cut.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Cut.txt), [`test/cases/CyclicPrec.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/CyclicPrec.txt), [`test/cases/DeepBinary.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/DeepBinary.txt), [`test/cases/DeepConflict.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/DeepConflict.txt), [`test/cases/DefineGroup.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/DefineGroup.txt), [`test/cases/Dialect.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Dialect.txt), [`test/cases/DynamicPrecedence.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/DynamicPrecedence.txt), [`test/cases/EmptyAfterLookahead.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/EmptyAfterLookahead.txt), [`test/cases/EmptyChoice.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/EmptyChoice.txt), [`test/cases/EmptyExpressions.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/EmptyExpressions.txt), [`test/cases/EmptyReduceAfterSkip.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/EmptyReduceAfterSkip.txt), [`test/cases/EmptyToken.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/EmptyToken.txt), [`test/cases/Eof.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Eof.txt), [`test/cases/ExplicitConflict.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ExplicitConflict.txt), [`test/cases/ExplicitInline.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ExplicitInline.txt), [`test/cases/ExternalProp.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ExternalProp.txt), [`test/cases/ExternalSpecializer.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ExternalSpecializer.txt), [`test/cases/ExternalTokens.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ExternalTokens.txt), [`test/cases/ForcedSkipReduce.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ForcedSkipReduce.txt), [`test/cases/InconsistentSkip.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/InconsistentSkip.txt), [`test/cases/InlineRule.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/InlineRule.txt), [`test/cases/InvalidTokenArg.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/InvalidTokenArg.txt), [`test/cases/LocalTokenSpecialize.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/LocalTokenSpecialize.txt), [`test/cases/LocalTokens.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/LocalTokens.txt), [`test/cases/LocalTokensBadMix.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/LocalTokensBadMix.txt), [`test/cases/LocalTokensBadSkip.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/LocalTokensBadSkip.txt), [`test/cases/LongerToken.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/LongerToken.txt), [`test/cases/MoveSkip.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/MoveSkip.txt), [`test/cases/NameRules.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/NameRules.txt), [`test/cases/NodeDeclaration.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/NodeDeclaration.txt), [`test/cases/NotLALR.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/NotLALR.txt), [`test/cases/OverlappingGroup.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/OverlappingGroup.txt), [`test/cases/OverlappingToken.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/OverlappingToken.txt), [`test/cases/PrecedenceOrder.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/PrecedenceOrder.txt), [`test/cases/Recover.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Recover.txt), [`test/cases/RecoverInsertInParent.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/RecoverInsertInParent.txt), [`test/cases/RecoverRecursiveEof.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/RecoverRecursiveEof.txt), [`test/cases/RecursiveToken.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/RecursiveToken.txt), [`test/cases/ScopedSkip.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ScopedSkip.txt), [`test/cases/SeparateConflictingTokens.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/SeparateConflictingTokens.txt), [`test/cases/SkipExpr.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/SkipExpr.txt), [`test/cases/SkipPosition.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/SkipPosition.txt), [`test/cases/Specialize.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Specialize.txt), [`test/cases/SpecializeWrong.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/SpecializeWrong.txt), [`test/cases/TailRecursiveToken.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TailRecursiveToken.txt), [`test/cases/TokenArgs.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TokenArgs.txt), [`test/cases/TokenExpr.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TokenExpr.txt), [`test/cases/TokenGroups.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TokenGroups.txt), [`test/cases/TokenPrecedence.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TokenPrecedence.txt), [`test/cases/TopName.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TopName.txt), [`test/cases/TrailingComma.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/TrailingComma.txt), [`test/cases/Tuple.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Tuple.txt), [`test/cases/UndefinedTokenRule.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/UndefinedTokenRule.txt), [`test/cases/Whitespace.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/Whitespace.txt), [`test/cases/WrongTokenArgs.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/WrongTokenArgs.txt), [`test/cases/ZeroLengthReduction.txt`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/cases/ZeroLengthReduction.txt), [`test/test-cases.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-cases.ts), [`test/test-parse.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-parse.ts), [`test/test-test.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-test.ts) | 135 (0 failed) |
| `@lezer/go` | [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/declarations.txt), [`test/expressions.txt`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/expressions.txt), [`test/literals.txt`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/literals.txt), [`test/source_files.txt`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/source_files.txt), [`test/statements.txt`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/statements.txt), [`test/test-go.js`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/test-go.js), [`test/types.txt`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/types.txt) | 66 (0 failed) |
| `@lezer/highlight` | — | — |
| `@lezer/html` | [`test/mixed.txt`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/mixed.txt), [`test/tags.txt`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/tags.txt), [`test/test-html.js`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/test-html.js), [`test/test-incremental.js`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/test-incremental.js), [`test/vue.txt`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/vue.txt) | 51 (1 failed) |
| `@lezer/java` | [`test/annotated-catch-alternatives.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/annotated-catch-alternatives.txt), [`test/annotated-creation-types.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/annotated-creation-types.txt), [`test/annotated-varargs.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/annotated-varargs.txt), [`test/assignments.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/assignments.txt), [`test/comments.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/comments.txt), [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/declarations.txt), [`test/expressions.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/expressions.txt), [`test/flexible-constructor-bodies.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/flexible-constructor-bodies.txt), [`test/instanceof-patterns.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/instanceof-patterns.txt), [`test/literals.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/literals.txt), [`test/method-modifiers.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/method-modifiers.txt), [`test/module-imports.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/module-imports.txt), [`test/qualified-super-method-references.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/qualified-super-method-references.txt), [`test/records.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/records.txt), [`test/sealed-types.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/sealed-types.txt), [`test/switch-rules.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/switch-rules.txt), [`test/test-java.js`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/test-java.js), [`test/text-block-crlf.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/text-block-crlf.txt), [`test/types.txt`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/types.txt) | 113 (0 failed) |
| `@lezer/javascript` | [`test/decorator.txt`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/decorator.txt), [`test/expression.txt`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/expression.txt), [`test/jsx.txt`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/jsx.txt), [`test/semicolon.txt`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/semicolon.txt), [`test/statement.txt`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/statement.txt), [`test/test-javascript.js`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/test-javascript.js), [`test/typescript.txt`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/typescript.txt) | 114 (0 failed) |
| `@lezer/json` | [`test/arrays.txt`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/arrays.txt), [`test/literals.txt`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/literals.txt), [`test/numbers.txt`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/numbers.txt), [`test/objects.txt`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/objects.txt), [`test/strings.txt`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/strings.txt), [`test/test-json.js`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/test-json.js) | 24 (0 failed) |
| `@lezer/lezer` | [`test/cases.txt`](https://code.haverbeke.berlin/lezer/lezer-grammar/src/commit/bd0f0b1b20eaebb680119865400a4b7f5c56602e/test/cases.txt), [`test/test-lezer.js`](https://code.haverbeke.berlin/lezer/lezer-grammar/src/commit/bd0f0b1b20eaebb680119865400a4b7f5c56602e/test/test-lezer.js) | 23 (0 failed) |
| `@lezer/lr` | Repository delegates tests to `@lezer/generator`. | — |
| `@lezer/markdown` | [`test/compare-tree.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/compare-tree.ts), [`test/spec.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/spec.ts), [`test/test-extension.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-extension.ts), [`test/test-incremental.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-incremental.ts), [`test/test-markdown.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-markdown.ts), [`test/test-nesting.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-nesting.ts), [`test/tsconfig.json`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/tsconfig.json) | 744 (0 failed) |
| `@lezer/php` | [`test/class.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/class.txt), [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/declarations.txt), [`test/expressions.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/expressions.txt), [`test/interpolation.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/interpolation.txt), [`test/literals.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/literals.txt), [`test/statements.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/statements.txt), [`test/string.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/string.txt), [`test/test-php.js`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/test-php.js), [`test/types.txt`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/types.txt) | 92 (0 failed) |
| `@lezer/python` | [`test/expression.txt`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/test/expression.txt), [`test/statement.txt`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/test/statement.txt), [`test/test-incremental.js`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/test/test-incremental.js), [`test/test-python.js`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/test/test-python.js) | 47 (0 failed) |
| `@lezer/rust` | [`test/additional-range-patterns.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/additional-range-patterns.txt), [`test/array-element-attributes.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/array-element-attributes.txt), [`test/associated-type-bounds.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/associated-type-bounds.txt), [`test/associated-type-definition-where.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/associated-type-definition-where.txt), [`test/async-closures.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/async-closures.txt), [`test/async.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/async.txt), [`test/attribute-name-value-expressions.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/attribute-name-value-expressions.txt), [`test/attributed-expression-statements.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/attributed-expression-statements.txt), [`test/bracketed-macro-rules.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/bracketed-macro-rules.txt), [`test/cast-less-equal.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/cast-less-equal.txt), [`test/comments.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/comments.txt), [`test/const-blocks.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/const-blocks.txt), [`test/const-parameter-defaults.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/const-parameter-defaults.txt), [`test/const-trait-bounds.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/const-trait-bounds.txt), [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/declarations.txt), [`test/declarative-macro-items.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/declarative-macro-items.txt), [`test/expressions.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/expressions.txt), [`test/extern-crate-self.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/extern-crate-self.txt), [`test/extern-crate-underscore.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/extern-crate-underscore.txt), [`test/generic-associated-types.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/generic-associated-types.txt), [`test/higher-ranked-dyn-bounds.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/higher-ranked-dyn-bounds.txt), [`test/impl-trait-question-bounds.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/impl-trait-question-bounds.txt), [`test/inferred-array-repeat-lengths.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/inferred-array-repeat-lengths.txt), [`test/labeled-blocks.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/labeled-blocks.txt), [`test/leading-or-patterns.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/leading-or-patterns.txt), [`test/let-chains.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/let-chains.txt), [`test/let-else.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/let-else.txt), [`test/literals.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/literals.txt), [`test/macro-token-punctuation.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/macro-token-punctuation.txt), [`test/macros.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/macros.txt), [`test/named-function-pointer-parameters.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/named-function-pointer-parameters.txt), [`test/named-variadic-parameters.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/named-variadic-parameters.txt), [`test/negative-const-arguments.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/negative-const-arguments.txt), [`test/nested-generic-lifetimes.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/nested-generic-lifetimes.txt), [`test/parenthesized-trait-bounds.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/parenthesized-trait-bounds.txt), [`test/patterns.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/patterns.txt), [`test/precise-capturing-bounds.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/precise-capturing-bounds.txt), [`test/raw-borrow-expressions.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/raw-borrow-expressions.txt), [`test/raw-lifetimes.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/raw-lifetimes.txt), [`test/safe-foreign-items.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/safe-foreign-items.txt), [`test/source-prefix.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/source-prefix.txt), [`test/struct-expression-turbofish.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/struct-expression-turbofish.txt), [`test/test-rust.js`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/test-rust.js), [`test/try-blocks.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/try-blocks.txt), [`test/tuple-struct-field-initializers.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/tuple-struct-field-initializers.txt), [`test/type-alias-where-clauses.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/type-alias-where-clauses.txt), [`test/types.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/types.txt), [`test/underscore-assignments.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/underscore-assignments.txt), [`test/underscore-use-aliases.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/underscore-use-aliases.txt), [`test/unnamed-constants.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/unnamed-constants.txt), [`test/unsafe-attributes.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/unsafe-attributes.txt), [`test/unsafe-foreign-blocks.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/unsafe-foreign-blocks.txt), [`test/whitespace.txt`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/whitespace.txt) | 217 (0 failed) |
| `@lezer/sass` | [`test/declarations.txt`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/test/declarations.txt), [`test/sass.txt`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/test/sass.txt), [`test/selector.txt`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/test/selector.txt), [`test/statements.txt`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/test/statements.txt), [`test/test-css.js`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/test/test-css.js) | 51 (0 failed) |
| `@lezer/xml` | [`test/tags.txt`](https://code.haverbeke.berlin/lezer/xml/src/commit/99f043a01c6a034573cafd47f9cf3338744fea5e/test/tags.txt), [`test/test-xml.js`](https://code.haverbeke.berlin/lezer/xml/src/commit/99f043a01c6a034573cafd47f9cf3338744fea5e/test/test-xml.js) | 15 (0 failed) |
| `@lezer/yaml` | [`test/basics.txt`](https://code.haverbeke.berlin/lezer/yaml/src/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd/test/basics.txt), [`test/spec.txt`](https://code.haverbeke.berlin/lezer/yaml/src/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd/test/spec.txt), [`test/test-yaml.js`](https://code.haverbeke.berlin/lezer/yaml/src/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd/test/test-yaml.js) | 129 (6 failed) |

### Executed upstream cases by suite

The section lists the exact test titles registered by the isolated Node runner, including dynamically registered grammar cases and CommonMark cases. A bracketed status marks release-oracle failures.

<details>
<summary>@codemirror/lang-go (13 cases)</summary>

**[`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-go/src/commit/b6aa0b765989c9bc0924def77fdef2f25be5ca70/test/test-complete.ts)** (13)

- Go local completion doesn't complete from nothing unless explicit
- Go local completion completes locals
- Go local completion completes locals defined in a list
- Go local completion completes locals defined as a set
- Go local completion completes constants
- Go local completion completes shorthand variables
- Go local completion completes function names
- Go local completion doesn't complete method names
- Go local completion completes arguments
- Go local completion completes imports
- Go local completion completes type names
- Go local completion completes from outer scopes
- Go local completion doesn't complete from inner or sibling scopes

</details>

<details>
<summary>@codemirror/lang-html (17 cases)</summary>

**[`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-html/src/commit/de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036/test/test-complete.ts)** (17)

- HTML completion completes tag names
- HTML completion doesn't complete from nothing unless explicit
- HTML completion completes at top level
- HTML completion completes inside an element
- HTML completion completes attribute names
- HTML completion completes attribute names explicitly
- HTML completion completes attribute values
- HTML completion completes the 2nd attribute's values
- HTML completion keeps quotes for attribute values
- HTML completion omits already closed quotes
- HTML completion can handle single quotes
- HTML completion completes close tags
- HTML completion completes partial close tags
- HTML completion only completes close tags that haven't already been closed
- HTML completion includes close tag in completion after less-than
- HTML completion completes allowed children
- HTML completion completes allowed children after unfinished opening tag

</details>

<details>
<summary>@codemirror/lang-javascript (22 cases)</summary>

**[`test/test-indent.ts`](https://code.haverbeke.berlin/codemirror/lang-javascript/src/commit/a202a000e8d3d107d1c340db933d9f09a828308a/test/test-indent.ts)** (19)

- javascript indentation indents argument blocks
- javascript indentation indents function args
- javascript indentation indents nested calls
- javascript indentation aligns lists
- javascript indentation indents unfinished nodes
- javascript indentation deindents else
- javascript indentation support multiple opening calls on a line
- javascript indentation supports opening brackets on their own line
- javascript indentation handles hanging braces
- javascript indentation indents case bodies
- javascript indentation indents method chains
- javascript indentation indents JSON-style
- javascript indentation indents continued properties
- javascript indentation doesn't get confused by continued param lists
- javascript indentation doesn't indent below labels
- javascript indentation properly indents function expression arguments
- javascript indentation indents arrow functions
- javascript indentation indents braceless structure
- javascript indentation indents JSX constructs

**[`test/test-syntax.ts`](https://code.haverbeke.berlin/codemirror/lang-javascript/src/commit/a202a000e8d3d107d1c340db933d9f09a828308a/test/test-syntax.ts)** (3)

- javascript syntax queries returns a tree
- javascript syntax queries keeps the tree up to date through changes
- javascript syntax queries reuses nodes when parsing big documents

</details>

<details>
<summary>@codemirror/lang-jinja (37 cases)</summary>

**[`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c/test/test-complete.ts)** (12)

- Jinja completion completes tags
- Jinja completion completes tag after an open tag
- Jinja completion completes filters
- Jinja completion completes filter after a bar
- Jinja completion completes filter in a filter statement
- Jinja completion completes expressions in a variable name
- Jinja completion completes expressions in a tag
- Jinja completion completes expressions in an interpolation
- Jinja completion doesn't complete in comments
- Jinja completion doesn't complete in strings
- Jinja completion completes custom globals
- Jinja completion can complete property names

**[`test/test-syntax.ts`](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c/test/test-syntax.ts)** (25)

- examples Comments
- examples Interpolation
- examples If
- examples For
- examples Raw
- examples Dashes on tags
- examples Block
- examples Extends
- examples Macro
- examples Call
- examples Filter
- examples Assignment
- examples Include
- examples Import
- examples Translation
- examples With
- examples Autoescape
- examples Literals
- examples Booleans
- examples Data Structures
- examples Operators
- examples Is Operator
- examples Properties
- examples Call expression
- examples If expression

</details>

<details>
<summary>@codemirror/lang-less (21 cases)</summary>

**[`test/test-parse-error.ts`](https://code.haverbeke.berlin/codemirror/lang-less/src/commit/a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c/test/test-parse-error.ts)** (21)

- Less parsing // Variables
- Less parsing @property: color;
- Less parsing @primary:  green;
- Less parsing // Properties as variables
- Less parsing // Parent selector join
- Less parsing .a:extend(.b) {}
- Less parsing pre:hover,
- Less parsing :nth-child(1n+3) {
- Less parsing // Merge
- Less parsing // Guarded namespace
- Less parsing .foo (@bg: #f5f5f5; @color: #900) {
- Less parsing // Named parameters
- Less parsing .mixin(...) {}
- Less parsing // Mixin guards
- Less parsing // Logic ops
- Less parsing // Aliasing
- Less parsing // Variable calls
- Less parsing // declare detached ruleset
- Less parsing @import (less) "foo.css";
- Less parsing @plugin "my-plugin";
- Less parsing // Detached without semi

</details>

<details>
<summary>@codemirror/lang-liquid (26 cases)</summary>

**[`test/test-liquid.ts`](https://code.haverbeke.berlin/codemirror/lang-liquid/src/commit/2afa0e21101505fdf5f433c14c5f757f90115179/test/test-liquid.ts)** (26)

- Liquid parsing Interpolation
- Liquid parsing Filters
- Liquid parsing Unknown tag
- Liquid parsing Named filter arguments
- Liquid parsing Unknown tag arguments
- Liquid parsing Unknown block tag
- Liquid parsing If
- Liquid parsing Operators
- Liquid parsing Booleans
- Liquid parsing Whitespace control
- Liquid parsing Case
- Liquid parsing For
- Liquid parsing Range
- Liquid parsing Cycle
- Liquid parsing Tablerow
- Liquid parsing Comment
- Liquid parsing Inline comment
- Liquid parsing Raw
- Liquid parsing Render
- Liquid parsing Liquid
- Liquid parsing Assign with filter
- Liquid parsing Keyword as variable in interpolation
- Liquid parsing Keyword as variable in tag
- Liquid parsing Keyword as variable in liquid tag
- Liquid parsing Multiple keywords as variables
- Liquid parsing Whitespace-trimming end comment

</details>

<details>
<summary>@codemirror/lang-markdown (57 cases)</summary>

**[`test/test-commands.ts`](https://code.haverbeke.berlin/codemirror/lang-markdown/src/commit/7c1d1986d689b603d4e65e2b578a008321e764b4/test/test-commands.ts)** (57)

- insertNewlineContinueMarkup doesn't continue anything at the top level
- insertNewlineContinueMarkup doesn't do anything in non-Markdown content
- insertNewlineContinueMarkup can continue blockquotes
- insertNewlineContinueMarkup will end blockquotes after two empty lines
- insertNewlineContinueMarkup will end nested blockquotes after two empty lines
- insertNewlineContinueMarkup can continue nested blockquotes
- insertNewlineContinueMarkup preserves the absence of a blockquote space
- insertNewlineContinueMarkup can continue bullet lists with dashes
- insertNewlineContinueMarkup can continue bullet lists with asterisks
- insertNewlineContinueMarkup can continue bullet lists with plus signs
- insertNewlineContinueMarkup can continue ordered lists with dots
- insertNewlineContinueMarkup can continue ordered lists with parens
- insertNewlineContinueMarkup can continue lists inside blockquotes
- insertNewlineContinueMarkup can continue markup for multiple cursors
- insertNewlineContinueMarkup can continue nested lists
- insertNewlineContinueMarkup will leave space before nested blockquotes
- insertNewlineContinueMarkup can drop trailing space when pressing enter in a blockquote
- insertNewlineContinueMarkup can move list markup when pressing enter directly after it
- insertNewlineContinueMarkup will preserve non-tight list after second item
- insertNewlineContinueMarkup will preserve tight list after second item
- insertNewlineContinueMarkup exits tight list after second item
- insertNewlineContinueMarkup can drop list markup after an empty line
- insertNewlineContinueMarkup deletes the first list marker
- insertNewlineContinueMarkup will keep the current ordered list number when moving a marker
- insertNewlineContinueMarkup can move list markup inside a blockquote
- insertNewlineContinueMarkup can preserve list tightness inside a blockquote
- insertNewlineContinueMarkup renumbers following ordered list items
- insertNewlineContinueMarkup renumbers after removed markers
- insertNewlineContinueMarkup stops renumbering on discontinuities
- insertNewlineContinueMarkup doesn't fire when the cursor is before the markup depth
- insertNewlineContinueMarkup doesn't fire in lazily continued paragraphs
- insertNewlineContinueMarkup continues list items
- insertNewlineContinueMarkup continues dedented list items
- insertNewlineContinueMarkup can lift out of one list level
- insertNewlineContinueMarkup can lift out of one list level and renumber
- insertNewlineContinueMarkup doesn't treat lines with content after the cursor as empty
- insertNewlineContinueMarkup doesn't take effect in fenced code
- insertNewlineContinueMarkup continues nested task lists at the right level
- insertNewlineContinueMarkup properly indents task lists nested 2 deep
- insertNewlineContinueMarkup handles tab-indentation
- deleteMarkupBackward does nothing in regular text
- deleteMarkupBackward does nothing at the top level
- deleteMarkupBackward can delete blockquote markers
- deleteMarkupBackward only deletes one marker at a time
- deleteMarkupBackward deletes trailing whitespace
- deleteMarkupBackward clears list markers
- deleteMarkupBackward removes extra indentation
- deleteMarkupBackward clears triple-space indentation
- deleteMarkupBackward clears one level of indentation
- deleteMarkupBackward deletes the first list marker immediately
- deleteMarkupBackward clears number markers in one go
- deleteMarkupBackward deletes nested list markers
- deleteMarkupBackward can delete for multiple cursors
- deleteMarkupBackward does noting in a continued list item
- deleteMarkupBackward doesn't delete normal text in continued list items
- deleteMarkupBackward normalizes whitespace on deleting
- deleteMarkupBackward doesn't kick in in a continued paragraph under a quote

</details>

<details>
<summary>@codemirror/lang-python (16 cases)</summary>

**[`test/test-indent.ts`](https://code.haverbeke.berlin/codemirror/lang-python/src/commit/b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47/test/test-indent.ts)** (16)

- python indentation indents bodies
- python indentation indents function arg lists
- python indentation indents nested bodies
- python indentation dedents except
- python indentation multi-line-block try-except
- python indentation multi-line-nested-block try-except
- python indentation match-case
- python indentation match-case-multi-line-block
- python indentation class-with-decorators
- python indentation list-comprehension
- python indentation multi-line-expressions
- python indentation async-function-and-with
- python indentation nested-functions
- python indentation type-hints-and-annotations
- python indentation multi-line-dict-comprehension
- python indentation multi-line-with-comments

</details>

<details>
<summary>@codemirror/lang-sql (56 cases)</summary>

**[`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-sql/src/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a/test/test-complete.ts)** (38)

- SQL completion completes table names
- SQL completion completes quoted table names
- SQL completion completes table names under schema
- SQL completion completes quoted table names under schema
- SQL completion completes quoted table names under quoted schema
- SQL completion completes column names
- SQL completion completes quoted column names
- SQL completion completes column names in quoted tables
- SQL completion completes column names in tables for a specific schema
- SQL completion completes quoted column names in tables for a specific schema
- SQL completion completes column names in quoted tables for a specific schema
- SQL completion completes column names in quoted tables for a specific quoted schema
- SQL completion completes quoted column names in quoted tables for a specific quoted schema
- SQL completion completes column names in bracket quoted tables with MSSQL
- SQL completion completes column names of aliased tables
- SQL completion completes column names of aliased quoted tables
- SQL completion completes column names of aliased tables for a specific schema
- SQL completion completes column names in aliased quoted tables for a specific schema
- SQL completion completes column names in aliased quoted tables for a specific quoted schema
- SQL completion completes aliased table names
- SQL completion completes bracket quoted aliases with MSSQL
- SQL completion includes closing quote in completion
- SQL completion keeps extra table completion properties
- SQL completion keeps extra column completion properties
- SQL completion supports a default table
- SQL completion supports alternate quoting styles
- SQL completion doesn't complete without identifier
- SQL completion does complete explicitly without identifier
- SQL completion adds identifiers for non-word completions
- SQL completion adds identifiers for upper case completions
- SQL completion can add MSSQL-style brackets as identifier quotes
- SQL completion supports nesting more than two deep
- SQL completion supports escaped dots in table names
- SQL completion supports nested schema declarations
- SQL completion supports self fields to specify table/schema completions
- SQL completion can complete keywords
- SQL completion can complete upper-case keywords
- SQL completion can transform keyword completions

**[`test/test-tokens.ts`](https://code.haverbeke.berlin/codemirror/lang-sql/src/commit/62abf00f18da6146b8de63f654a48b0faabd9f7a/test/test-tokens.ts)** (18)

- Parse MySQL tokens parses quoted bit-value literals
- Parse MySQL tokens parses unquoted bit-value literals
- Parse PostgreSQL tokens parses quoted bit-value literals
- Parse PostgreSQL tokens parses quoted bit-value literals
- Parse PostgreSQL tokens parses double dollar quoted string literals
- Parse PostgreSQL tokens parses tagged double dollar quoted string literals
- Parse BigQuery tokens parses quoted bytes literals in single quotes
- Parse BigQuery tokens parses quoted bytes literals in double quotes
- Parse BigQuery tokens parses bytes literals in single quotes
- Parse BigQuery tokens parses bytes literals in double quotes
- Parse PL/SQL tokens parses alternative quoting mechanism - []
- Parse PL/SQL tokens parses alternative quoting mechanism - {}
- Parse PL/SQL tokens parses alternative quoting mechanism - &lt;&gt;
- Parse PL/SQL tokens parses alternative quoting mechanism - ()
- Parse PL/SQL tokens parses alternative quoting mechanism - custom
- Parse PL/SQL tokens parses alternative quoting mechanism - uppercase Q
- Parse PL/SQL tokens parses alternative quoting mechanism - unclosed
- Parse MSSQL tokens parses brackets as QuotedIdentifier

</details>

<details>
<summary>@codemirror/lang-xml (17 cases)</summary>

**[`test/test-complete.ts`](https://code.haverbeke.berlin/codemirror/lang-xml/src/commit/6fb53b56f59167def8d13f6838113c7f09c70984/test/test-complete.ts)** (17)

- XML completion completes closing tags
- XML completion completes attributes after a tag name
- XML completion completes attributes after a partial name
- XML completion completes attributes after another attribute
- XML completion completes attribute values
- XML completion completes partial attribute values
- XML completion completes locally defined attribute values
- XML completion doesn't complete for attributes without values
- XML completion completes tag names after a partial name
- XML completion completes tag names after a tag start
- XML completion completes closing tag names
- XML completion completes tags when in text
- XML completion doesn't complete close tags for already-closed elements
- XML completion only completes tags when explicit is true
- XML completion can attach extra info to completions
- XML completion completes the top element
- XML completion completes pre-provided text

</details>

<details>
<summary>@codemirror/language (13 cases)</summary>

**[`test/test-fold.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-fold.ts)** (2)

- Folding stores fold state
- Folding can store fold state as JSON

**[`test/test-stream-parser.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts)** (7)

- StreamLanguage can parse content
- StreamLanguage can reuse state on updates
- StreamLanguage can find the correct parse state for indentation
- StreamLanguage will make up a state when the viewport is far away from the frontier
- StreamLanguage doesn't parse beyond the viewport
- StreamLanguage supports gaps
- StreamLanguage accepts custom token types

**[`test/test-syntax.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts)** (4)

- ParseContext can parse a document
- ParseContext can parse incrementally
- Indentation tracks indent units
- Indentation errors for bad indent units

</details>

<details>
<summary>@lezer/common (34 cases)</summary>

**[`test/test-mix.ts`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/test-mix.ts)** (5)

- parseMixed reuses inner parses after an edit in a stopped parse
- parseMixed finds nested regions over several advance calls
- parseMixed never moves parsedPos backwards
- parseMixed can be stopped while finding nested regions
- parseMixed keeps overlay ranges when finding nested regions takes several steps

**[`test/test-tree.ts`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/test-tree.ts)** (29)

- SyntaxNode can resolve at the top level
- SyntaxNode can resolve deeper
- SyntaxNode can resolve in a large tree
- SyntaxNode caches resolved parents
- SyntaxNode skips anonymous nodes
- SyntaxNode allows access to the underlying tree
- SyntaxNode getChild can get children by group
- SyntaxNode getChild can get single children
- SyntaxNode getChild can get children between others
- TreeCursor iterates over all nodes
- TreeCursor iterates over all nodes in reverse
- TreeCursor works with internal iteration
- TreeCursor handles iterating out of bounds
- TreeCursor internal iteration can be limited to a range
- TreeCursor can leave nodes
- TreeCursor can move to a given position
- TreeCursor can move into a parent node
- TreeCursor can move to a specific sibling
- TreeCursor isn't slow
- TreeCursor can produce nodes
- TreeCursor can produce node from cursors created from nodes
- TreeCursor reuses nodes in buffers
- TreeCursor skips anonymous nodes
- TreeCursor stops at anonymous nodes when configured as full
- matchContext can match on nodes
- matchContext can match wildcards
- matchContext can mismatch on nodes
- matchContext can match on cursor
- Tree.build doesn't over-state the look-ahead of balanced repeat nodes

</details>

<details>
<summary>@lezer/cpp (116 cases)</summary>

**[`test/test-cpp.js`](https://code.haverbeke.berlin/lezer/cpp/src/commit/c6585ded0c374a238e5deb822df848ee145548f6/test/test-cpp.js)** (116)

- ambiguities template functions vs relational expressions
- ambiguities function declarations vs variable initializations
- ambiguities template classes vs relational expressions
- cpp20 Concept definition
- cpp20 Concept definition with requires expression
- cpp20 Requires clauses and expressions
- cpp20 Compound requirements
- cpp20 Nested requirements
- cpp20 Constraints
- cpp20 Namespace definitions
- cpp20 Namespace alias definitions
- cpp20 Reference declarations
- cpp20 R-value reference declarations
- cpp20 Function-try-block definitions
- cpp20 Inline try method definitions
- cpp20 Classes with inheritance
- cpp20 Attributes on declarations
- cpp20 Constinit/consteval declarations
- cpp20 Ref-qualifiers
- cpp20 Default comparison declarations
- cpp20 Parameter pack expansions
- cpp20 User-defined literals
- cpp20 Coroutines
- cpp20 Fold Expressions
- cpp20 Range-based for loops
- cpp20 Attributes
- cpp20 Modules
- declarations Namespace definitions
- declarations Using declarations
- declarations Reference declarations
- declarations R-value reference declarations
- declarations Inline method definitions
- declarations Inline method definitions with overrides
- declarations Virtual method declarations
- declarations Constructor and destructor declarations
- declarations Forward class declaration
- declarations Forward function declarations
- declarations Classes with inheritance
- declarations Classes with final virt specifier
- declarations Nested classes
- declarations Macro noise
- declarations Friend declarations
- declarations Default member initializers
- declarations Function parameters with default values
- declarations Declarations with attributes
- declarations Operator overload declarations
- declarations Template declarations
- declarations Template template declarations
- declarations Template specializations
- declarations Template methods
- declarations Templates with optional type parameters
- declarations Templates with optional anonymous parameters
- declarations Declarations with braced initializer lists
- declarations Empty function bodies
- declarations Explicit template instantiations
- declarations Structured binding declarations
- declarations Constexpr declarations
- declarations Variadic templates
- declarations Enums
- declarations static_assert declarations
- declarations Cast operator overload declarations
- declarations Restrict
- declarations Ignored args
- definitions Scoped function definitions
- definitions Vararg definition
- definitions Constructor definitions
- definitions Explicit constructor definitions
- definitions Explicit constructor declaration
- definitions Destructor in class
- definitions Default and deleted methods
- definitions Destructor definitions
- definitions Inline template function
- expressions Scoped function calls
- expressions Compound literals without parentheses
- expressions Explicit destructor calls
- expressions New and Delete expressions
- expressions Initializer lists as arguments
- expressions Lambda expressions
- expressions Nested template calls
- expressions Comma expressions at the start of blocks
- expressions Nullptr
- expressions Raw string literals
- expressions Template calls
- expressions Parameter pack expansions
- expressions Concatenated string literals
- expressions Primitive types ctor
- expressions Array assignment expression
- expressions Reference arg
- expressions Numbers
- expressions Initializer list
- expressions Assignment with Initializer List
- expressions Chain of less-than operators
- microsoft declaration specs
- preprocessor Line comment after #define value
- preprocessor #define without comment
- preprocessor Line comment after #define with macro params
- preprocessor Line comment after #if
- statements Returning braced initializer lists
- statements Range-based for loops
- statements Constexpr if statements
- statements If statements with declarations
- statements Try/catch statements
- statements Throw statements
- statements Noexcept specifier
- statements Throw specifier
- statements Assignment
- statements Switch statement
- statements For loop
- statements Prefers Call Expression to Function Declaration
- types The auto type
- types Namespaced types
- types Dependent type names
- types Template types with empty argument lists
- types Function types as template arguments
- types Decltype
- types Trailing return type

</details>

<details>
<summary>@lezer/css (52 cases)</summary>

**[`test/test-css.js`](https://code.haverbeke.berlin/lezer/css/src/commit/78087d942b033f4e5979ca12dfbea76ea2b881a5/test/test-css.js)** (52)

- declarations Function calls
- declarations Calls where each argument has multiple values
- declarations Color literals
- declarations Numbers
- declarations Binary arithmetic operators
- declarations Strings
- declarations URLs
- declarations Important declarations
- declarations Comments right after numbers
- declarations Unfinished rule
- declarations Variable names
- declarations Trailing comma
- declarations Space before colon
- declarations Empty value
- declarations Bracketed values
- declarations Call to variables
- declarations Pseudo Page Selector
- declarations Font Feature Values
- declarations Container with name
- selector Universal selectors
- selector Type selectors
- selector Class selectors
- selector Id selectors
- selector Id selections that look like colors
- selector Attribute selectors
- selector Pseudo-class selectors
- selector Pseudo-element selectors
- selector Child selectors
- selector Descendant selectors
- selector Nesting selectors
- selector Relative selectors
- selector Sibling selectors
- selector The :not selector
- selector Namespaced Selector
- selector Namespaced Attribute Selector
- statements Empty stylesheets
- statements Import statements
- statements Namespace statements
- statements Keyframes statements
- statements Keyframes statements with range
- statements Keyframes statements with range and multiple keyframe selectors
- statements Media statements
- statements Supports statements
- statements Charset statements
- statements Other at-statements
- statements Unterminated Comment
- statements Escaped identifiers
- statements Scope
- statements If Expressions
- statements Nested Pseudo-Class
- statements Comparison in if
- statements Calls in comparison

</details>

<details>
<summary>@lezer/generator (135 cases)</summary>

**[`test/test-cases.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-cases.ts)** (103)

- Cases AlternativeTop/Recognize "a"
- Cases AlternativeTop/Recognize "a" 
- Cases AlternativeTop/Recognize "b" 
- Cases AnyChar/Matches any char
- Cases AnyChar/Matches astral chars
- Cases AnyChar/Doesn't match multiple chars
- Cases Astral/Tokens with astral characters
- Cases AstralRuleName/Rules with astral characters
- Cases AutoDelimTag/Assigns delimiter node props
- Cases AutoDelimTag/Sees through rules
- Cases AutoDelimTag/Doesn't assign delim when tokens self-close
- Cases AutoDelimTag/Doesn't assign delim when tokens are part of a choice
- Cases AutoDelimTag/Recognizes named literals
- Cases BadGroup fails
- Cases BadPseudoProp fails
- Cases BinaryExpr/Parenthesized
- Cases BinaryExpr/Associativity
- Cases BinaryExpr/Precedence
- Cases BinaryExpr/Mixed precedence
- Cases BinaryExpr/Duplicate operator
- Cases BinaryExpr/Dropped character 
- Cases BinaryExpr/Missing operator
- Cases Conflict/Arrow
- Cases Conflict/Paren expr
- Cases ConflictingTopName fails
- Cases Cut/Statement is block
- Cases CyclicPrec fails
- Cases DeepBinary/Can parse a very deep set of expressions
- Cases DeepConflict/Resolve
- Cases DefineGroup/Adds the group prop
- Cases Dialect/No dialect
- Cases Dialect/No dialect, error
- Cases Dialect/Dialect A 
- Cases Dialect/Dialect A, error 
- Cases Dialect/Dialect B 
- Cases Dialect/Both dialects 
- Cases DynamicPrecedence/Prefers As
- Cases DynamicPrecedence/Can parse Bs
- Cases DynamicPrecedence/Will use penalized rules when necessary
- Cases EmptyAfterLookahead/Doesn't produce corrupt trees
- Cases EmptyChoice fails
- Cases EmptyExpressions/Ignores empty expressions
- Cases EmptyReduceAfterSkip/Keeps the empty reduction after the skipped token
- Cases EmptyToken fails
- Cases Eof/Matches EOF markers
- Cases ExplicitConflict fails
- Cases ExplicitInline/Compiles
- Cases ExternalProp/Attaches the prop
- Cases ExternalSpecializer/Produces specialized tokens
- Cases ExternalTokens/Uses external tokens
- Cases ForcedSkipReduce/Properly terminates unfinished skipped terms
- Cases InconsistentSkip fails
- Cases InlineRule/Assigns tags to tagged expressions
- Cases InvalidTokenArg fails
- Cases LocalTokenSpecialize/Assigns the proper group to states
- Cases LocalTokens/Can parse else tokens
- Cases LocalTokensBadMix fails
- Cases LocalTokensBadSkip fails
- Cases LongerToken/Properly splits tokens
- Cases MoveSkip/Puts skipped tokens before optional content outside of a node
- Cases MoveSkip/Puts them inside if the node continues
- Cases MoveSkip/Can handle multiple comments
- Cases NameRules/Uses names assigned to rules
- Cases NodeDeclaration/Adds a document node
- Cases NodeDeclaration/Applies punctuation info
- Cases NotLALR/Can parse
- Cases OverlappingGroup fails
- Cases OverlappingToken fails
- Cases PrecedenceOrder/Doesn't create an accidental ordering
- Cases Recover/Can resynchronize to an outer context
- Cases Recover/Properly places end-of-file errors
- Cases RecoverInsertInParent/It inserts the error for insertion in the right place
- Cases RecoverRecursiveEof/Incomplete
- Cases RecursiveToken fails
- Cases ScopedSkip/Applies the correct skip rules
- Cases ScopedSkip/Marks invalid whitespace
- Cases SeparateConflictingTokens/Token from unrelated state can't shadow
- Cases SkipExpr/Can skip the simple part of the skip expression
- Cases SkipExpr/Outputs tags from skipped content
- Cases SkipPosition/Puts skipped content in the right tree position
- Cases Specialize/Can use a contextual keyword as regular identifier
- Cases Specialize/Can not use a non-contextual keyword as identifier
- Cases Specialize/Use of extended token can be determined by next token
- Cases SpecializeWrong fails
- Cases TailRecursiveToken/Single part
- Cases TailRecursiveToken/Interpolation
- Cases TailRecursiveToken/Dollar signs
- Cases TokenArgs/Allows parameterized tokens
- Cases TokenArgs/Tokens can call other tokens
- Cases TokenExpr/Word tokens
- Cases TokenExpr/Numbers and operators
- Cases TokenGroups/Disambiguates division from regexp
- Cases TokenPrecedence/Token precedence
- Cases TopName/It keeps a lower-case top rule name
- Cases TrailingComma/With trailing comma
- Cases TrailingComma/Without trailing comma
- Cases Tuple/Can parse with trailing comma
- Cases Tuple/Can parse without trailing comma
- Cases UndefinedTokenRule fails
- Cases Whitespace/Skips whitespace
- Cases Whitespace/Skips comments
- Cases WrongTokenArgs fails
- Cases ZeroLengthReduction/Puts zero-length reductions in the right parent

**[`test/test-parse.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-parse.ts)** (31)

- parsing can parse incrementally
- parsing assigns the correct node positions
- parsing can resolve positions in buffers
- parsing can resolve positions in trees
- parsing supports forward iteration in buffers
- parsing supports forward iteration in trees
- parsing supports partial forward iteration in buffers
- parsing supports partial forward iteration in trees
- parsing can skip individual nodes during iteration
- parsing doesn't incorrectly reuse nodes
- parsing can cache skipped content
- parsing doesn't get slow on long invalid input
- parsing supports input ranges
- parsing doesn't reuse nodes whose tokens looked ahead beyond the unchanged fragments
- sequences balances parsed sequences
- sequences creates a tree for long content-less repeats
- sequences balancing doesn't get confused by skipped nodes
- sequences caches parts of sequences
- sequences assigns the right positions to sequences
- multiple tops parses named tops
- multiple tops parses first top as default
- mixed languages can mix grammars
- mixed languages supports conditional nesting
- mixed languages can parse incrementally across nesting
- mixed languages can create overlays
- mixed languages adds a mount even for empty nodes
- mixed languages can resolve a stack
- mixed languages reuses ranges from previous parses
- mixed languages properly handles fragment offsets
- mixed languages supports nested overlays
- mixed languages re-parses cut-off inner parses even if the outer tree was finished

**[`test/test-test.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-test.ts)** (1)

- test handle parser error

</details>

<details>
<summary>@lezer/go (66 cases)</summary>

**[`test/test-go.js`](https://code.haverbeke.berlin/lezer/go/src/commit/a419e05c2a992ffbb53411904ee02dde3e728b37/test/test-go.js)** (66)

- declarations Single const declarations without types
- declarations Single const declarations with types
- declarations Grouped const declarations
- declarations Const declarations with implicit values
- declarations Var declarations without types
- declarations Var declarations with types
- declarations Var declarations with no expressions
- declarations Grouped var declarations
- declarations Function declarations
- declarations Single-line function declarations
- declarations Variadic function declarations
- declarations Method declarations
- declarations Type declarations
- expressions Call expressions
- expressions Nested call expressions
- expressions Generic call expressions
- expressions Calls to 'make' and 'new'
- expressions Selector expressions
- expressions Indexing expressions
- expressions Type assertion expressions
- expressions Type conversion expressions
- expressions Unary expressions
- literals Int literals
- literals Float literals
- literals Rune literals
- literals Imaginary literals
- literals String literals
- literals Slice literals
- literals Array literals with implicit length
- literals Map literals
- literals Struct literals
- literals Function literals
- source_files Package clauses
- source_files Single import declarations
- source_files Grouped import declarations
- source_files Block comments
- source_files Comments with asterisks
- source_files Non-ascii variable names
- statements Declaration statements
- statements Expression statements
- statements Send statements
- statements Increment/Decrement statements
- statements Assignment statements
- statements Short var declarations
- statements If statements
- statements For statements
- statements Switch statements
- statements Type switch statements
- statements Select statements
- statements Go and defer statements
- statements Nested statement blocks
- statements Labels at the ends of statement blocks
- statements Empty statements
- statements Nested control statements
- statements Top-level statements
- types Qualified type names
- types Array types
- types Slice types
- types Struct types
- types Interface types
- types Interface embedded struct types
- types Map types
- types Pointer types
- types Channel types
- types Function types
- types Type Aliases

</details>

<details>
<summary>@lezer/html (51 cases)</summary>

**[`test/test-html.js`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/test-html.js)** (47)

- mixed Doesn't parse VB as JS
- mixed Does parse type-less script tags as JS
- mixed Still doesn't end script tags on closing tags
- mixed Missing end tag
- mixed JS with script type
- mixed JS with unquoted script type
- mixed Error in JS
- tags Regular tag
- tags Nested tag
- tags Attribute
- tags Multiple attributes
- tags Value-less attributes
- tags Unquoted attributes
- tags Unquoted attributes with slashes
- tags Single-quoted attributes
- tags Entities
- tags Doctype
- tags Processing instructions
- tags Comments
- tags Mismatched tag
- tags Unclosed tag
- tags Ignore pseudo-xml self-closers
- tags Unclosed implicitly closed tag
- tags Nested mismatched tag
- tags Incomplete close tag
- tags Re-synchronize close tags
- tags Top-level mismatched close tag
- tags Self-closing tags
- tags Implicitly closed
- tags Closed by sibling
- tags Closed by sibling at top
- tags Textarea
- tags Script
- tags Doesn't get confused by a stray ampersand
- tags Can ignore mismatches 
- tags Can handle lone close tags 
- tags Parses ampersands in attributes
- tags Supports self-closing dialect 
- tags Allows self-closing in foreign elements
- tags Parses multiple unfinished tags in a row **[oracle failed]**
- tags Allows self-closing on special tags 
- tags Only treats less-than as opening a tag when followed by a name
- vue Parses Vue builtin directives
- vue Parses Vue :is shorthand syntax
- vue Parses Vue @click shorthand syntax
- vue Parses Vue @submit.prevent shorthand syntax
- vue Parses Vue Dynamic Arguments

**[`test/test-incremental.js`](https://code.haverbeke.berlin/lezer/html/src/commit/36d7e20ef97982ed97e27ab63151326b8ed2ba53/test/test-incremental.js)** (4)

- Incremental parsing doesn't get confused by reused opening tags
- Incremental parsing can handle a renamed opening tag after a self-closing
- Incremental parsing is okay with nameless elements
- Incremental parsing doesn't get confused by an invalid close tag receiving a matching open tag

</details>

<details>
<summary>@lezer/java (113 cases)</summary>

**[`test/test-java.js`](https://code.haverbeke.berlin/lezer/java/src/commit/76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0/test/test-java.js)** (113)

- annotated-catch-alternatives annotated multi-catch alternative
- annotated-creation-types annotated object creation type
- annotated-creation-types annotated array creation type
- annotated-varargs annotated varargs ellipsis
- annotated-varargs multiple annotations before a varargs ellipsis
- annotated-varargs annotated array varargs
- assignments assignment precedence and right associativity
- assignments parenthesized assignment targets
- assignments field and array targets with parenthesized receivers
- assignments parenthesized operands in initializers
- assignments assignments in full expression contexts
- assignments assignments in conditional operands
- assignments lambdas in conditional and cast expressions
- assignments parenthesized assignments in unary operands
- assignments tolerant binary assignment left operands
- assignments tolerant unary cast and update assignment left operands
- assignments tolerant conditional parenthesized and call assignment left operands
- assignments assignments in lambda bodies
- assignments recover an incomplete binary assignment inside a method
- assignments recover an incomplete parenthesized assignment inside a method
- assignments recover an incomplete compound assignment inside a method
- assignments recover an incomplete conditional assignment inside a method
- comments comment
- comments comments and literals
- declarations local variable
- declarations local array variable
- declarations module
- declarations module with normal annotation
- declarations module with marker annotation
- declarations module with single element annotation
- declarations package_declaration
- declarations module directive
- declarations module directive with requires, exports, opens, uses and provides
- declarations single type import declaration
- declarations type_import_on_declaraction
- declarations single static import declaration
- declarations static import on demand declaration
- declarations class declaration
- declarations class declaration involving public, private, abstract and superclass
- declarations class declaration with implements
- declarations class declaration with body
- declarations interface declaration
- declarations interface declaration with extends
- declarations interface with annotation type declaration
- declarations method declaration
- declarations constructor declaration
- declarations throws
- declarations object instantiation
- declarations variable declaration
- declarations enum declaration
- expressions standalone assignment expression
- expressions standalone binary expression
- expressions instanceof expressions
- expressions if statements
- expressions if statements with braces
- expressions if statements with assignment without braces
- expressions if then else statement
- expressions nested if then else statements
- expressions ternary expressions
- expressions for statement
- expressions Enhanced for statements
- expressions while statement
- expressions try-with-resources statements
- expressions return statement
- expressions annotation
- expressions marker annotation
- expressions single element annotation
- expressions lambda expression
- expressions switch statement
- expressions type arguments
- expressions wildcard
- expressions type arguments with generic types
- expressions empty type arguments
- expressions method references
- expressions text block
- expressions precedence
- expressions Unicode identifiers
- expressions Switch Expression
- expressions Class Literal
- flexible-constructor-bodies statements before an explicit constructor invocation
- instanceof-patterns instanceof type pattern
- instanceof-patterns annotated final instanceof type pattern
- literals decimal integer literals
- literals hex integer literals
- literals binary integer literal
- literals floating point literals
- literals boolean literals
- literals character literals
- literals string literals
- literals null literals
- literals char escapes
- literals octal escapes
- literals ascii escapes
- method-modifiers default interface method
- method-modifiers synchronized method
- method-modifiers default method with another modifier
- method-modifiers synchronized method with another modifier
- module-imports module import declaration
- module-imports module remains a contextual identifier
- qualified-super-method-references qualified super method reference
- qualified-super-method-references enclosing class super method reference
- qualified-super-method-references qualified super method reference with type arguments
- records record declaration
- records generic record with an interface
- records record with a variable arity component and compact constructor
- sealed-types sealed class declarations
- sealed-types sealed interface declarations
- sealed-types contextual sealed words remain identifiers
- switch-rules switch statement rules
- switch-rules multiple constants in a traditional switch label
- text-block-crlf CRLF text block
- types integral types
- types floating point types

</details>

<details>
<summary>@lezer/javascript (114 cases)</summary>

**[`test/test-javascript.js`](https://code.haverbeke.berlin/lezer/javascript/src/commit/779f6a9fbb302df49457a0e8c58bc7ff14b7ee14/test/test-javascript.js)** (114)

- decorator Decorators on classes and class fields
- decorator Multiple decorators
- decorator Member decorators
- decorator Call decorators
- decorator Parenthesized decorators
- decorator Parameter decorators
- expression Minimal
- expression Strings
- expression Numbers
- expression Identifiers
- expression RegExps
- expression Arrays
- expression Functions
- expression Arrow functions
- expression Arrow function followed by comma
- expression Long potential arrow function
- expression Ternary operator
- expression Type operators
- expression Delete
- expression Void
- expression Augmented assignment
- expression Operator precedence
- expression Rest args
- expression Forward slashes after parenthesized expressions
- expression Yield expressions
- expression Template strings
- expression Atoms
- expression Objects
- expression Method definitions
- expression Keyword property names
- expression Generator functions
- expression Member expressions
- expression Callback chain
- expression Function calls
- expression Constructor calls
- expression Await Expressions
- expression Numeric operators
- expression Boolean operators
- expression Bitwise operators
- expression Relational operators
- expression Word operators
- expression Assignments
- expression Comma operator
- expression Punctuation
- expression Doesn't choke on unfinished ternary operator
- expression Can handle unterminated template literals
- expression Ternary with leading-dot number
- jsx Self-closing element 
- jsx Regular element 
- jsx Fragment 
- jsx Namespaced name 
- jsx Member name 
- jsx Nested tags 
- jsx Attributes 
- semicolon No semicolons
- semicolon Continued expressions on new line
- semicolon Doesn't parse postfix ops on a new line
- semicolon Eagerly cut return/break/continue
- semicolon Cut return regardless of whitespace
- statement Variable declaration
- statement Function declaration
- statement Async functions
- statement If statements
- statement While loop
- statement Labels
- statement Try
- statement Switch
- statement For
- statement Labeled statements
- statement Classes
- statement Private properties
- statement Computed properties
- statement Imports
- statement Exports
- statement Empty statements
- statement Comments
- statement Recover from invalid char
- statement Sync back to statement
- statement Destructuring
- statement Property pattern with default
- statement Generators
- statement Hashbang
- statement new.target
- typescript Undefined and Null Type 
- typescript Type declaration 
- typescript Type predicate 
- typescript Type alias 
- typescript Enum declaration 
- typescript Interface declaration 
- typescript Call type args 
- typescript Advanced types 
- typescript Prefix union/intersection
- typescript Prefix cast 
- typescript No prefix cast in JSX 
- typescript Class definition 
- typescript Arrow with type params 
- typescript Template types 
- typescript Extending complex types 
- typescript Object type 
- typescript Conditional Type 
- typescript Generic Function Type 
- typescript Satisfies operator 
- typescript Override modifier on properties 
- typescript Class extending expression 
- typescript Declare syntax 
- typescript Declare this in a Function 
- typescript Prefers type parameters to comparison operators 
- typescript Type parameters vs JSX 
- typescript Destructured parameters in function signature 
- typescript Instantiated expression 
- typescript Not instantiated 
- typescript Allows computed properties in types 
- typescript Binary type operators 
- typescript Allows this parameters in function types 

</details>

<details>
<summary>@lezer/json (24 cases)</summary>

**[`test/test-json.js`](https://code.haverbeke.berlin/lezer/json/src/commit/a48f95d0d403b8b13f14d466216bf017dacd7a34/test/test-json.js)** (24)

- arrays Empty Array
- arrays Array With One Value
- arrays Array With Multiple Values
- literals True
- literals False
- literals Null
- numbers Simple Integer
- numbers Zero By Itself Is Ok
- numbers Leading Zeros Aren't Ok
- numbers Optional Minus Sign
- numbers Decimal Digits
- numbers Must Have Digits After Decimal
- numbers Exponent: Lowercase e
- numbers Exponent: Uppercase E
- numbers Exponent: Optional Plus Sign
- numbers Exponent: Optional Minus Sign
- numbers Exponent Without Digit Is Not Ok
- objects Empty Object
- objects One Property
- objects Multiple Properties
- strings Empty String
- strings Non-empty String
- strings All The Valid One-Character Escapes
- strings Unicode Escape

</details>

<details>
<summary>@lezer/lezer (23 cases)</summary>

**[`test/test-lezer.js`](https://code.haverbeke.berlin/lezer/lezer-grammar/src/commit/bd0f0b1b20eaebb680119865400a4b7f5c56602e/test/test-lezer.js)** (23)

- cases Precedence
- cases Top rule
- cases Skip rule
- cases Skip scope
- cases Rule
- cases Rule with props
- cases Rule with params
- cases Call expression
- cases Scoped rule name
- cases Empty expression
- cases Inline rule
- cases Precedence marker
- cases Ambiguity marker
- cases Character sets
- cases Specialization
- cases Comments
- cases Context declaration
- cases External token declaration
- cases External prop declaration
- cases Tokens declaration
- cases Token precedence
- cases Token conflict
- cases Char Classes

</details>

<details>
<summary>@lezer/markdown (744 cases)</summary>

**[`test/test-extension.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-extension.ts)** (53)

- Extension Tables (example 198)
- Extension Tables (example 199)
- Extension Tables (example 200)
- Extension Tables (example 201)
- Extension Tables (example 202)
- Extension Tables (example 203)
- Extension Tables (example 204)
- Extension Tables (example 205)
- Extension Tables (in blockquote)
- Extension Tables (empty header)
- Extension Tables (nested list)
- Extension Tables (end paragraph)
- Extension Tables (invalid tables don't end paragraph)
- Extension Tables (end paragraph in list)
- Extension Task list (example 279)
- Extension Task list (example 280)
- Extension Autolink (example 622)
- Extension Autolink (example 623)
- Extension Autolink (example 624)
- Extension Autolink (example 625)
- Extension Autolink (example 626)
- Extension Autolink (example 627)
- Extension Autolink (example 628)
- Extension Autolink (example 629)
- Extension Autolink (example 630)
- Extension Autolink (example 631)
- Extension Autolink (example 632)
- Extension Autolink (example 633)
- Extension Autolink (example 634)
- Extension Autolink (example 635)
- Extension Task list (in ordered list)
- Extension Task list (versus table)
- Extension Task list (versus setext header)
- Extension Strikethrough (example 491)
- Extension Strikethrough (example 492)
- Extension Strikethrough (nested)
- Extension Strikethrough (overlapping)
- Extension Strikethrough (escaped)
- Extension Strikethrough around spaces
- Extension Subscript
- Extension Subscript (no spaces)
- Extension Subscript (escapes)
- Extension Superscript
- Extension Superscript (no spaces)
- Extension Superscript (escapes)
- Extension Emoji
- Extension Emoji (format)
- Extension Disable syntax
- Extension Autolink (.co.uk)
- Extension Autolink (email .co.uk)
- Extension Autolink (http://www.foo-bar.com/)
- Extension Autolink (exclude underscores)
- Extension Autolink (in image)

**[`test/test-incremental.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-incremental.ts)** (26)

- Markdown incremental parsing can produce the proper tree
- Markdown incremental parsing reuses nodes from the previous parse
- Markdown incremental parsing can reuse content for a change in a block context
- Markdown incremental parsing can handle deleting a quote mark
- Markdown incremental parsing can handle adding to a quoted block
- Markdown incremental parsing can handle a change in a post-linkref paragraph
- Markdown incremental parsing can handle a change in a paragraph-adjacent linkrefs
- Markdown incremental parsing can deal with multiple changes applied separately
- Markdown incremental parsing works when a change happens directly after a block
- Markdown incremental parsing works when a change deletes a blank line after a paragraph
- Markdown incremental parsing doesn't get confused by removing paragraph-breaking markup
- Markdown incremental parsing survives random changes
- Markdown incremental parsing can handle large documents
- Markdown incremental parsing properly re-parses a continued indented code block
- Markdown incremental parsing properly re-parses a continued list
- Markdown incremental parsing can recover from incremental parses that stop in the middle of a list
- Markdown incremental parsing preserves nested list containers when resuming a partial parse
- Markdown incremental parsing can reuse list items
- Markdown incremental parsing can reuse regular blocks before a continuable block
- Markdown incremental parsing returns a tree starting at the first range
- Markdown incremental parsing Allows gaps in the input
- Markdown incremental parsing can reuse nodes at the end of the document
- Markdown incremental parsing places reused nodes at the right position when there are gaps before them
- Markdown incremental parsing can reuse anonymous grouping nodes
- Markdown incremental parsing avoids building highly unbalanced trees for repeated appends
- Markdown incremental parsing doesn't get confused by lookahead from an extension

**[`test/test-markdown.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-markdown.ts)** (658)

- CommonMark spec Tabs (example 1)
- CommonMark spec Tabs (example 2)
- CommonMark spec Tabs (example 3)
- CommonMark spec Tabs (example 4)
- CommonMark spec Tabs (example 5)
- CommonMark spec Tabs (example 6)
- CommonMark spec Tabs (example 7)
- CommonMark spec Tabs (example 8)
- CommonMark spec Tabs (example 9)
- CommonMark spec Tabs (example 10)
- CommonMark spec Tabs (example 11)
- CommonMark spec Precedence (example 12)
- CommonMark spec Thematic breaks (example 13)
- CommonMark spec Thematic breaks (example 14)
- CommonMark spec Thematic breaks (example 15)
- CommonMark spec Thematic breaks (example 16)
- CommonMark spec Thematic breaks (example 17)
- CommonMark spec Thematic breaks (example 18)
- CommonMark spec Thematic breaks (example 19)
- CommonMark spec Thematic breaks (example 20)
- CommonMark spec Thematic breaks (example 21)
- CommonMark spec Thematic breaks (example 22)
- CommonMark spec Thematic breaks (example 23)
- CommonMark spec Thematic breaks (example 24)
- CommonMark spec Thematic breaks (example 25)
- CommonMark spec Thematic breaks (example 26)
- CommonMark spec Thematic breaks (example 27)
- CommonMark spec Thematic breaks (example 28)
- CommonMark spec Thematic breaks (example 29)
- CommonMark spec Thematic breaks (example 30)
- CommonMark spec Thematic breaks (example 31)
- CommonMark spec ATX headings (example 32)
- CommonMark spec ATX headings (example 33)
- CommonMark spec ATX headings (example 34)
- CommonMark spec ATX headings (example 35)
- CommonMark spec ATX headings (example 36)
- CommonMark spec ATX headings (example 37)
- CommonMark spec ATX headings (example 38)
- CommonMark spec ATX headings (example 39)
- CommonMark spec ATX headings (example 40)
- CommonMark spec ATX headings (example 41)
- CommonMark spec ATX headings (example 42)
- CommonMark spec ATX headings (example 43)
- CommonMark spec ATX headings (example 44)
- CommonMark spec ATX headings (example 45)
- CommonMark spec ATX headings (example 46)
- CommonMark spec ATX headings (example 47)
- CommonMark spec ATX headings (example 48)
- CommonMark spec ATX headings (example 49)
- CommonMark spec Setext headings (example 50)
- CommonMark spec Setext headings (example 51)
- CommonMark spec Setext headings (example 52)
- CommonMark spec Setext headings (example 53)
- CommonMark spec Setext headings (example 54)
- CommonMark spec Setext headings (example 55)
- CommonMark spec Setext headings (example 56)
- CommonMark spec Setext headings (example 57)
- CommonMark spec Setext headings (example 58)
- CommonMark spec Setext headings (example 59)
- CommonMark spec Setext headings (example 60)
- CommonMark spec Setext headings (example 61)
- CommonMark spec Setext headings (example 62)
- CommonMark spec Setext headings (example 63)
- CommonMark spec Setext headings (example 64)
- CommonMark spec Setext headings (example 65)
- CommonMark spec Setext headings (example 66)
- CommonMark spec Setext headings (example 67)
- CommonMark spec Setext headings (example 68)
- CommonMark spec Setext headings (example 69)
- CommonMark spec Setext headings (example 70)
- CommonMark spec Setext headings (example 71)
- CommonMark spec Setext headings (example 72)
- CommonMark spec Setext headings (example 73)
- CommonMark spec Setext headings (example 74)
- CommonMark spec Setext headings (example 75)
- CommonMark spec Setext headings (example 76)
- CommonMark spec Indented code blocks (example 77)
- CommonMark spec Indented code blocks (example 78)
- CommonMark spec Indented code blocks (example 79)
- CommonMark spec Indented code blocks (example 80)
- CommonMark spec Indented code blocks (example 81)
- CommonMark spec Indented code blocks (example 82)
- CommonMark spec Indented code blocks (example 83)
- CommonMark spec Indented code blocks (example 84)
- CommonMark spec Indented code blocks (example 85)
- CommonMark spec Indented code blocks (example 86)
- CommonMark spec Indented code blocks (example 87)
- CommonMark spec Indented code blocks (example 88)
- CommonMark spec Fenced code blocks (example 89)
- CommonMark spec Fenced code blocks (example 90)
- CommonMark spec Fenced code blocks (example 91)
- CommonMark spec Fenced code blocks (example 92)
- CommonMark spec Fenced code blocks (example 93)
- CommonMark spec Fenced code blocks (example 94)
- CommonMark spec Fenced code blocks (example 95)
- CommonMark spec Fenced code blocks (example 96)
- CommonMark spec Fenced code blocks (example 97)
- CommonMark spec Fenced code blocks (example 98)
- CommonMark spec Fenced code blocks (example 99)
- CommonMark spec Fenced code blocks (example 100)
- CommonMark spec Fenced code blocks (example 101)
- CommonMark spec Fenced code blocks (example 102)
- CommonMark spec Fenced code blocks (example 103)
- CommonMark spec Fenced code blocks (example 104)
- CommonMark spec Fenced code blocks (example 105)
- CommonMark spec Fenced code blocks (example 106)
- CommonMark spec Fenced code blocks (example 107)
- CommonMark spec Fenced code blocks (example 108)
- CommonMark spec Fenced code blocks (example 109)
- CommonMark spec Fenced code blocks (example 110)
- CommonMark spec Fenced code blocks (example 111)
- CommonMark spec Fenced code blocks (example 112)
- CommonMark spec Fenced code blocks (example 113)
- CommonMark spec Fenced code blocks (example 114)
- CommonMark spec Fenced code blocks (example 115)
- CommonMark spec Fenced code blocks (example 116)
- CommonMark spec Fenced code blocks (example 117)
- CommonMark spec HTML blocks (example 118)
- CommonMark spec HTML blocks (example 119)
- CommonMark spec HTML blocks (example 120)
- CommonMark spec HTML blocks (example 121)
- CommonMark spec HTML blocks (example 122)
- CommonMark spec HTML blocks (example 123)
- CommonMark spec HTML blocks (example 124)
- CommonMark spec HTML blocks (example 125)
- CommonMark spec HTML blocks (example 126)
- CommonMark spec HTML blocks (example 127)
- CommonMark spec HTML blocks (example 128)
- CommonMark spec HTML blocks (example 129)
- CommonMark spec HTML blocks (example 130)
- CommonMark spec HTML blocks (example 131)
- CommonMark spec HTML blocks (example 132)
- CommonMark spec HTML blocks (example 133)
- CommonMark spec HTML blocks (example 134)
- CommonMark spec HTML blocks (example 135)
- CommonMark spec HTML blocks (example 136)
- CommonMark spec HTML blocks (example 137)
- CommonMark spec HTML blocks (example 138)
- CommonMark spec HTML blocks (example 139)
- CommonMark spec HTML blocks (example 140)
- CommonMark spec HTML blocks (example 141)
- CommonMark spec HTML blocks (example 142)
- CommonMark spec HTML blocks (example 143)
- CommonMark spec HTML blocks (example 144)
- CommonMark spec HTML blocks (example 145)
- CommonMark spec HTML blocks (example 146)
- CommonMark spec HTML blocks (example 147)
- CommonMark spec HTML blocks (example 148)
- CommonMark spec HTML blocks (example 149)
- CommonMark spec HTML blocks (example 150)
- CommonMark spec HTML blocks (example 151)
- CommonMark spec HTML blocks (example 152)
- CommonMark spec HTML blocks (example 153)
- CommonMark spec HTML blocks (example 154)
- CommonMark spec HTML blocks (example 155)
- CommonMark spec HTML blocks (example 156)
- CommonMark spec HTML blocks (example 157)
- CommonMark spec HTML blocks (example 158)
- CommonMark spec HTML blocks (example 159)
- CommonMark spec HTML blocks (example 160)
- CommonMark spec Link reference definitions (example 161)
- CommonMark spec Link reference definitions (example 162)
- CommonMark spec Link reference definitions (example 163)
- CommonMark spec Link reference definitions (example 164)
- CommonMark spec Link reference definitions (example 165)
- CommonMark spec Link reference definitions (example 166)
- CommonMark spec Link reference definitions (example 167)
- CommonMark spec Link reference definitions (example 168)
- CommonMark spec Link reference definitions (example 169)
- CommonMark spec Link reference definitions (example 170)
- CommonMark spec Link reference definitions (example 171)
- CommonMark spec Link reference definitions (example 172)
- CommonMark spec Link reference definitions (example 173)
- CommonMark spec Link reference definitions (example 174)
- CommonMark spec Link reference definitions (example 175)
- CommonMark spec Link reference definitions (example 176)
- CommonMark spec Link reference definitions (example 177)
- CommonMark spec Link reference definitions (example 178)
- CommonMark spec Link reference definitions (example 179)
- CommonMark spec Link reference definitions (example 180)
- CommonMark spec Link reference definitions (example 181)
- CommonMark spec Link reference definitions (example 182)
- CommonMark spec Link reference definitions (example 183)
- CommonMark spec Link reference definitions (example 184)
- CommonMark spec Link reference definitions (example 185)
- CommonMark spec Link reference definitions (example 186)
- CommonMark spec Link reference definitions (example 187)
- CommonMark spec Link reference definitions (example 188)
- CommonMark spec Paragraphs (example 189)
- CommonMark spec Paragraphs (example 190)
- CommonMark spec Paragraphs (example 191)
- CommonMark spec Paragraphs (example 192)
- CommonMark spec Paragraphs (example 193)
- CommonMark spec Paragraphs (example 194)
- CommonMark spec Paragraphs (example 195)
- CommonMark spec Paragraphs (example 196)
- CommonMark spec Blank lines (example 197)
- CommonMark spec Block quotes (example 198)
- CommonMark spec Block quotes (example 199)
- CommonMark spec Block quotes (example 200)
- CommonMark spec Block quotes (example 201)
- CommonMark spec Block quotes (example 202)
- CommonMark spec Block quotes (example 203)
- CommonMark spec Block quotes (example 204)
- CommonMark spec Block quotes (example 205)
- CommonMark spec Block quotes (example 206)
- CommonMark spec Block quotes (example 207)
- CommonMark spec Block quotes (example 208)
- CommonMark spec Block quotes (example 209)
- CommonMark spec Block quotes (example 210)
- CommonMark spec Block quotes (example 211)
- CommonMark spec Block quotes (example 212)
- CommonMark spec Block quotes (example 213)
- CommonMark spec Block quotes (example 214)
- CommonMark spec Block quotes (example 215)
- CommonMark spec Block quotes (example 216)
- CommonMark spec Block quotes (example 217)
- CommonMark spec Block quotes (example 218)
- CommonMark spec Block quotes (example 219)
- CommonMark spec Block quotes (example 220)
- CommonMark spec Block quotes (example 221)
- CommonMark spec Block quotes (example 222)
- CommonMark spec List items (example 223)
- CommonMark spec List items (example 224)
- CommonMark spec List items (example 225)
- CommonMark spec List items (example 226)
- CommonMark spec List items (example 227)
- CommonMark spec List items (example 228)
- CommonMark spec List items (example 229)
- CommonMark spec List items (example 230)
- CommonMark spec List items (example 231)
- CommonMark spec List items (example 232)
- CommonMark spec List items (example 233)
- CommonMark spec List items (example 234)
- CommonMark spec List items (example 235)
- CommonMark spec List items (example 236)
- CommonMark spec List items (example 237)
- CommonMark spec List items (example 238)
- CommonMark spec List items (example 239)
- CommonMark spec List items (example 240)
- CommonMark spec List items (example 241)
- CommonMark spec List items (example 242)
- CommonMark spec List items (example 243)
- CommonMark spec List items (example 244)
- CommonMark spec List items (example 245)
- CommonMark spec List items (example 246)
- CommonMark spec List items (example 247)
- CommonMark spec List items (example 248)
- CommonMark spec List items (example 249)
- CommonMark spec List items (example 250)
- CommonMark spec List items (example 251)
- CommonMark spec List items (example 252)
- CommonMark spec List items (example 253)
- CommonMark spec List items (example 254)
- CommonMark spec List items (example 255)
- CommonMark spec List items (example 256)
- CommonMark spec List items (example 257)
- CommonMark spec List items (example 258)
- CommonMark spec List items (example 259)
- CommonMark spec List items (example 260)
- CommonMark spec List items (example 261)
- CommonMark spec List items (example 262)
- CommonMark spec List items (example 263)
- CommonMark spec List items (example 264)
- CommonMark spec List items (example 265)
- CommonMark spec List items (example 266)
- CommonMark spec List items (example 267)
- CommonMark spec List items (example 268)
- CommonMark spec List items (example 269)
- CommonMark spec List items (example 270)
- CommonMark spec Lists (example 271)
- CommonMark spec Lists (example 272)
- CommonMark spec Lists (example 273)
- CommonMark spec Lists (example 274)
- CommonMark spec Lists (example 275)
- CommonMark spec Lists (example 276)
- CommonMark spec Lists (example 277)
- CommonMark spec Lists (example 278)
- CommonMark spec Lists (example 279)
- CommonMark spec Lists (example 280)
- CommonMark spec Lists (example 281)
- CommonMark spec Lists (example 282)
- CommonMark spec Lists (example 283)
- CommonMark spec Lists (example 284)
- CommonMark spec Lists (example 285)
- CommonMark spec Lists (example 286)
- CommonMark spec Lists (example 287)
- CommonMark spec Lists (example 288)
- CommonMark spec Lists (example 289)
- CommonMark spec Lists (example 290)
- CommonMark spec Lists (example 291)
- CommonMark spec Lists (example 292)
- CommonMark spec Lists (example 293)
- CommonMark spec Lists (example 294)
- CommonMark spec Lists (example 295)
- CommonMark spec Lists (example 296)
- CommonMark spec Backslash escapes (example 297)
- CommonMark spec Backslash escapes (example 299)
- CommonMark spec Backslash escapes (example 300)
- CommonMark spec Backslash escapes (example 301)
- CommonMark spec Backslash escapes (example 302)
- CommonMark spec Backslash escapes (example 303)
- CommonMark spec Backslash escapes (example 304)
- CommonMark spec Backslash escapes (example 305)
- CommonMark spec Backslash escapes (example 306)
- CommonMark spec Backslash escapes (example 307)
- CommonMark spec Backslash escapes (example 308)
- CommonMark spec Backslash escapes (example 309)
- CommonMark spec Backslash escapes (example 310)
- CommonMark spec Inlines (example 298)
- CommonMark spec Entity and numeric character references (example 311)
- CommonMark spec Entity and numeric character references (example 312)
- CommonMark spec Entity and numeric character references (example 313)
- CommonMark spec Entity and numeric character references (example 314)
- CommonMark spec Entity and numeric character references (example 315)
- CommonMark spec Entity and numeric character references (example 316)
- CommonMark spec Entity and numeric character references (example 317)
- CommonMark spec Entity and numeric character references (example 318)
- CommonMark spec Entity and numeric character references (example 319)
- CommonMark spec Entity and numeric character references (example 320)
- CommonMark spec Entity and numeric character references (example 321)
- CommonMark spec Entity and numeric character references (example 322)
- CommonMark spec Entity and numeric character references (example 323)
- CommonMark spec Entity and numeric character references (example 324)
- CommonMark spec Entity and numeric character references (example 325)
- CommonMark spec Entity and numeric character references (example 326)
- CommonMark spec Entity and numeric character references (example 327)
- CommonMark spec Code spans (example 328)
- CommonMark spec Code spans (example 329)
- CommonMark spec Code spans (example 330)
- CommonMark spec Code spans (example 331)
- CommonMark spec Code spans (example 332)
- CommonMark spec Code spans (example 333)
- CommonMark spec Code spans (example 334)
- CommonMark spec Code spans (example 335)
- CommonMark spec Code spans (example 336)
- CommonMark spec Code spans (example 337)
- CommonMark spec Code spans (example 338)
- CommonMark spec Code spans (example 339)
- CommonMark spec Code spans (example 340)
- CommonMark spec Code spans (example 341)
- CommonMark spec Code spans (example 342)
- CommonMark spec Code spans (example 343)
- CommonMark spec Code spans (example 344)
- CommonMark spec Code spans (example 345)
- CommonMark spec Code spans (example 346)
- CommonMark spec Code spans (example 347)
- CommonMark spec Code spans (example 348)
- CommonMark spec Code spans (example 349)
- CommonMark spec Emphasis and strong emphasis (example 350)
- CommonMark spec Emphasis and strong emphasis (example 351)
- CommonMark spec Emphasis and strong emphasis (example 352)
- CommonMark spec Emphasis and strong emphasis (example 353)
- CommonMark spec Emphasis and strong emphasis (example 354)
- CommonMark spec Emphasis and strong emphasis (example 355)
- CommonMark spec Emphasis and strong emphasis (example 356)
- CommonMark spec Emphasis and strong emphasis (example 357)
- CommonMark spec Emphasis and strong emphasis (example 358)
- CommonMark spec Emphasis and strong emphasis (example 359)
- CommonMark spec Emphasis and strong emphasis (example 360)
- CommonMark spec Emphasis and strong emphasis (example 361)
- CommonMark spec Emphasis and strong emphasis (example 362)
- CommonMark spec Emphasis and strong emphasis (example 363)
- CommonMark spec Emphasis and strong emphasis (example 364)
- CommonMark spec Emphasis and strong emphasis (example 365)
- CommonMark spec Emphasis and strong emphasis (example 366)
- CommonMark spec Emphasis and strong emphasis (example 367)
- CommonMark spec Emphasis and strong emphasis (example 368)
- CommonMark spec Emphasis and strong emphasis (example 369)
- CommonMark spec Emphasis and strong emphasis (example 370)
- CommonMark spec Emphasis and strong emphasis (example 371)
- CommonMark spec Emphasis and strong emphasis (example 372)
- CommonMark spec Emphasis and strong emphasis (example 373)
- CommonMark spec Emphasis and strong emphasis (example 374)
- CommonMark spec Emphasis and strong emphasis (example 375)
- CommonMark spec Emphasis and strong emphasis (example 376)
- CommonMark spec Emphasis and strong emphasis (example 377)
- CommonMark spec Emphasis and strong emphasis (example 378)
- CommonMark spec Emphasis and strong emphasis (example 379)
- CommonMark spec Emphasis and strong emphasis (example 380)
- CommonMark spec Emphasis and strong emphasis (example 381)
- CommonMark spec Emphasis and strong emphasis (example 382)
- CommonMark spec Emphasis and strong emphasis (example 383)
- CommonMark spec Emphasis and strong emphasis (example 384)
- CommonMark spec Emphasis and strong emphasis (example 385)
- CommonMark spec Emphasis and strong emphasis (example 386)
- CommonMark spec Emphasis and strong emphasis (example 387)
- CommonMark spec Emphasis and strong emphasis (example 388)
- CommonMark spec Emphasis and strong emphasis (example 389)
- CommonMark spec Emphasis and strong emphasis (example 390)
- CommonMark spec Emphasis and strong emphasis (example 391)
- CommonMark spec Emphasis and strong emphasis (example 392)
- CommonMark spec Emphasis and strong emphasis (example 393)
- CommonMark spec Emphasis and strong emphasis (example 394)
- CommonMark spec Emphasis and strong emphasis (example 395)
- CommonMark spec Emphasis and strong emphasis (example 396)
- CommonMark spec Emphasis and strong emphasis (example 397)
- CommonMark spec Emphasis and strong emphasis (example 398)
- CommonMark spec Emphasis and strong emphasis (example 399)
- CommonMark spec Emphasis and strong emphasis (example 400)
- CommonMark spec Emphasis and strong emphasis (example 401)
- CommonMark spec Emphasis and strong emphasis (example 402)
- CommonMark spec Emphasis and strong emphasis (example 403)
- CommonMark spec Emphasis and strong emphasis (example 404)
- CommonMark spec Emphasis and strong emphasis (example 405)
- CommonMark spec Emphasis and strong emphasis (example 406)
- CommonMark spec Emphasis and strong emphasis (example 407)
- CommonMark spec Emphasis and strong emphasis (example 408)
- CommonMark spec Emphasis and strong emphasis (example 409)
- CommonMark spec Emphasis and strong emphasis (example 410)
- CommonMark spec Emphasis and strong emphasis (example 411)
- CommonMark spec Emphasis and strong emphasis (example 412)
- CommonMark spec Emphasis and strong emphasis (example 413)
- CommonMark spec Emphasis and strong emphasis (example 414)
- CommonMark spec Emphasis and strong emphasis (example 415)
- CommonMark spec Emphasis and strong emphasis (example 416)
- CommonMark spec Emphasis and strong emphasis (example 417)
- CommonMark spec Emphasis and strong emphasis (example 418)
- CommonMark spec Emphasis and strong emphasis (example 419)
- CommonMark spec Emphasis and strong emphasis (example 420)
- CommonMark spec Emphasis and strong emphasis (example 421)
- CommonMark spec Emphasis and strong emphasis (example 422)
- CommonMark spec Emphasis and strong emphasis (example 423)
- CommonMark spec Emphasis and strong emphasis (example 424)
- CommonMark spec Emphasis and strong emphasis (example 425)
- CommonMark spec Emphasis and strong emphasis (example 426)
- CommonMark spec Emphasis and strong emphasis (example 427)
- CommonMark spec Emphasis and strong emphasis (example 428)
- CommonMark spec Emphasis and strong emphasis (example 429)
- CommonMark spec Emphasis and strong emphasis (example 430)
- CommonMark spec Emphasis and strong emphasis (example 431)
- CommonMark spec Emphasis and strong emphasis (example 432)
- CommonMark spec Emphasis and strong emphasis (example 433)
- CommonMark spec Emphasis and strong emphasis (example 434)
- CommonMark spec Emphasis and strong emphasis (example 435)
- CommonMark spec Emphasis and strong emphasis (example 436)
- CommonMark spec Emphasis and strong emphasis (example 437)
- CommonMark spec Emphasis and strong emphasis (example 438)
- CommonMark spec Emphasis and strong emphasis (example 439)
- CommonMark spec Emphasis and strong emphasis (example 440)
- CommonMark spec Emphasis and strong emphasis (example 441)
- CommonMark spec Emphasis and strong emphasis (example 442)
- CommonMark spec Emphasis and strong emphasis (example 443)
- CommonMark spec Emphasis and strong emphasis (example 444)
- CommonMark spec Emphasis and strong emphasis (example 445)
- CommonMark spec Emphasis and strong emphasis (example 446)
- CommonMark spec Emphasis and strong emphasis (example 447)
- CommonMark spec Emphasis and strong emphasis (example 448)
- CommonMark spec Emphasis and strong emphasis (example 449)
- CommonMark spec Emphasis and strong emphasis (example 450)
- CommonMark spec Emphasis and strong emphasis (example 451)
- CommonMark spec Emphasis and strong emphasis (example 452)
- CommonMark spec Emphasis and strong emphasis (example 453)
- CommonMark spec Emphasis and strong emphasis (example 454)
- CommonMark spec Emphasis and strong emphasis (example 455)
- CommonMark spec Emphasis and strong emphasis (example 456)
- CommonMark spec Emphasis and strong emphasis (example 457)
- CommonMark spec Emphasis and strong emphasis (example 458)
- CommonMark spec Emphasis and strong emphasis (example 459)
- CommonMark spec Emphasis and strong emphasis (example 460)
- CommonMark spec Emphasis and strong emphasis (example 461)
- CommonMark spec Emphasis and strong emphasis (example 462)
- CommonMark spec Emphasis and strong emphasis (example 463)
- CommonMark spec Emphasis and strong emphasis (example 464)
- CommonMark spec Emphasis and strong emphasis (example 465)
- CommonMark spec Emphasis and strong emphasis (example 466)
- CommonMark spec Emphasis and strong emphasis (example 467)
- CommonMark spec Emphasis and strong emphasis (example 468)
- CommonMark spec Emphasis and strong emphasis (example 469)
- CommonMark spec Emphasis and strong emphasis (example 470)
- CommonMark spec Emphasis and strong emphasis (example 471)
- CommonMark spec Emphasis and strong emphasis (example 472)
- CommonMark spec Emphasis and strong emphasis (example 473)
- CommonMark spec Emphasis and strong emphasis (example 474)
- CommonMark spec Emphasis and strong emphasis (example 475)
- CommonMark spec Emphasis and strong emphasis (example 476)
- CommonMark spec Emphasis and strong emphasis (example 477)
- CommonMark spec Emphasis and strong emphasis (example 478)
- CommonMark spec Emphasis and strong emphasis (example 479)
- CommonMark spec Emphasis and strong emphasis (example 480)
- CommonMark spec Links (example 481)
- CommonMark spec Links (example 482)
- CommonMark spec Links (example 483)
- CommonMark spec Links (example 484)
- CommonMark spec Links (example 485)
- CommonMark spec Links (example 486)
- CommonMark spec Links (example 487)
- CommonMark spec Links (example 488)
- CommonMark spec Links (example 489)
- CommonMark spec Links (example 490)
- CommonMark spec Links (example 491)
- CommonMark spec Links (example 492)
- CommonMark spec Links (example 493)
- CommonMark spec Links (example 494)
- CommonMark spec Links (example 495)
- CommonMark spec Links (example 496)
- CommonMark spec Links (example 497)
- CommonMark spec Links (example 498)
- CommonMark spec Links (example 499)
- CommonMark spec Links (example 500)
- CommonMark spec Links (example 501)
- CommonMark spec Links (example 502)
- CommonMark spec Links (example 503)
- CommonMark spec Links (example 504)
- CommonMark spec Links (example 505)
- CommonMark spec Links (example 506)
- CommonMark spec Links (example 507)
- CommonMark spec Links (example 508)
- CommonMark spec Links (example 509)
- CommonMark spec Links (example 510)
- CommonMark spec Links (example 511)
- CommonMark spec Links (example 512)
- CommonMark spec Links (example 513)
- CommonMark spec Links (example 514)
- CommonMark spec Links (example 515)
- CommonMark spec Links (example 516)
- CommonMark spec Links (example 517)
- CommonMark spec Links (example 518)
- CommonMark spec Links (example 519)
- CommonMark spec Links (example 520)
- CommonMark spec Links (example 521)
- CommonMark spec Links (example 522)
- CommonMark spec Links (example 523)
- CommonMark spec Links (example 524)
- CommonMark spec Links (example 525)
- CommonMark spec Links (example 526)
- CommonMark spec Links (example 527)
- CommonMark spec Links (example 528)
- CommonMark spec Links (example 529)
- CommonMark spec Links (example 530)
- CommonMark spec Links (example 531)
- CommonMark spec Links (example 532)
- CommonMark spec Links (example 533)
- CommonMark spec Links (example 534)
- CommonMark spec Links (example 535)
- CommonMark spec Links (example 536)
- CommonMark spec Links (example 537)
- CommonMark spec Links (example 538)
- CommonMark spec Links (example 539)
- CommonMark spec Links (example 540)
- CommonMark spec Links (example 541)
- CommonMark spec Links (example 542)
- CommonMark spec Links (example 543)
- CommonMark spec Links (example 544)
- CommonMark spec Links (example 545)
- CommonMark spec Links (example 546)
- CommonMark spec Links (example 547)
- CommonMark spec Links (example 548)
- CommonMark spec Links (example 549)
- CommonMark spec Links (example 550)
- CommonMark spec Links (example 551)
- CommonMark spec Links (example 552)
- CommonMark spec Links (example 553)
- CommonMark spec Links (example 554)
- CommonMark spec Links (example 555)
- CommonMark spec Links (example 556)
- CommonMark spec Links (example 557)
- CommonMark spec Links (example 558)
- CommonMark spec Links (example 559)
- CommonMark spec Links (example 560)
- CommonMark spec Links (example 561)
- CommonMark spec Links (example 562)
- CommonMark spec Links (example 563)
- CommonMark spec Links (example 564)
- CommonMark spec Links (example 565)
- CommonMark spec Links (example 566)
- CommonMark spec Links (example 567)
- CommonMark spec Images (example 568)
- CommonMark spec Images (example 569)
- CommonMark spec Images (example 570)
- CommonMark spec Images (example 571)
- CommonMark spec Images (example 572)
- CommonMark spec Images (example 573)
- CommonMark spec Images (example 574)
- CommonMark spec Images (example 575)
- CommonMark spec Images (example 576)
- CommonMark spec Images (example 577)
- CommonMark spec Images (example 578)
- CommonMark spec Images (example 579)
- CommonMark spec Images (example 580)
- CommonMark spec Images (example 581)
- CommonMark spec Images (example 582)
- CommonMark spec Images (example 583)
- CommonMark spec Images (example 584)
- CommonMark spec Images (example 585)
- CommonMark spec Images (example 586)
- CommonMark spec Images (example 587)
- CommonMark spec Images (example 588)
- CommonMark spec Images (example 589)
- CommonMark spec Autolinks (example 590)
- CommonMark spec Autolinks (example 591)
- CommonMark spec Autolinks (example 592)
- CommonMark spec Autolinks (example 593)
- CommonMark spec Autolinks (example 594)
- CommonMark spec Autolinks (example 595)
- CommonMark spec Autolinks (example 596)
- CommonMark spec Autolinks (example 597)
- CommonMark spec Autolinks (example 598)
- CommonMark spec Autolinks (example 599)
- CommonMark spec Autolinks (example 600)
- CommonMark spec Autolinks (example 601)
- CommonMark spec Autolinks (example 602)
- CommonMark spec Autolinks (example 603)
- CommonMark spec Autolinks (example 604)
- CommonMark spec Autolinks (example 605)
- CommonMark spec Autolinks (example 606)
- CommonMark spec Autolinks (example 607)
- CommonMark spec Autolinks (example 608)
- CommonMark spec Raw HTML (example 609)
- CommonMark spec Raw HTML (example 610)
- CommonMark spec Raw HTML (example 611)
- CommonMark spec Raw HTML (example 612)
- CommonMark spec Raw HTML (example 613)
- CommonMark spec Raw HTML (example 614)
- CommonMark spec Raw HTML (example 615)
- CommonMark spec Raw HTML (example 616)
- CommonMark spec Raw HTML (example 617)
- CommonMark spec Raw HTML (example 618)
- CommonMark spec Raw HTML (example 619)
- CommonMark spec Raw HTML (example 620)
- CommonMark spec Raw HTML (example 621)
- CommonMark spec Raw HTML (example 622)
- CommonMark spec Raw HTML (example 623)
- CommonMark spec Raw HTML (example 624)
- CommonMark spec Raw HTML (example 625)
- CommonMark spec Raw HTML (example 626)
- CommonMark spec Raw HTML (example 627)
- CommonMark spec Raw HTML (example 628)
- CommonMark spec Raw HTML (example 629)
- CommonMark spec Hard line breaks (example 630)
- CommonMark spec Hard line breaks (example 631)
- CommonMark spec Hard line breaks (example 632)
- CommonMark spec Hard line breaks (example 633)
- CommonMark spec Hard line breaks (example 634)
- CommonMark spec Hard line breaks (example 635)
- CommonMark spec Hard line breaks (example 636)
- CommonMark spec Hard line breaks (example 637)
- CommonMark spec Hard line breaks (example 638)
- CommonMark spec Hard line breaks (example 639)
- CommonMark spec Hard line breaks (example 640)
- CommonMark spec Hard line breaks (example 641)
- CommonMark spec Hard line breaks (example 642)
- CommonMark spec Hard line breaks (example 643)
- CommonMark spec Hard line breaks (example 644)
- CommonMark spec Soft line breaks (example 645)
- CommonMark spec Soft line breaks (example 646)
- CommonMark spec Textual content (example 647)
- CommonMark spec Textual content (example 648)
- CommonMark spec Textual content (example 649)
- Custom Markdown tests Quote markers don't end up inside inner list items
- Custom Markdown tests Nested bullet lists don't break ordered list parsing
- Custom Markdown tests Creates a code node for blank-line fenced blocks
- Custom Markdown tests Can immediately end an opened blockquote
- Custom Markdown tests Doesn't get confused by tabs indenting a list item
- Custom Markdown tests Parses horizontal rules when setext headers are disabled
- Custom Markdown tests Matches emphasis/strong marks by their original size
- Custom Markdown tests Treats textarea as a single HTML block
- Custom Markdown tests Emits nodes for quote markers before a setext header underline

**[`test/test-nesting.ts`](https://code.haverbeke.berlin/lezer/markdown/src/commit/8d0600bd5aaf3b16c54399c0c19aa833079a9534/test/test-nesting.ts)** (7)

- Code parsing parses HTML blocks
- Code parsing parses inline HTML
- Code parsing parses indented code
- Code parsing parses fenced code
- Code parsing allows gaps in fenced code
- Code parsing passes fenced code info
- Code parsing can parse disjoint ranges

</details>

<details>
<summary>@lezer/php (92 cases)</summary>

**[`test/test-php.js`](https://code.haverbeke.berlin/lezer/php/src/commit/5222344cf05e15c86d5bd480e2d523e611a30be5/test/test-php.js)** (92)

- class Abstract class
- class Anonymous classes
- class Conditional class definition
- class Class constant modifiers
- class Final class
- class Implicitly public properties and methods
- class Property Types
- class Constructor Property Promotion
- class Promoted Property Attributes
- class Class constant
- declarations Interface declarations
- declarations Use declarations
- declarations Use Groups
- declarations Namespace names in namespaces
- declarations Class declarations
- declarations Class declarations with base classes
- declarations Function parameters
- declarations Functions with default parameters
- declarations Static variables in functions
- declarations Defining Constants
- declarations Attributes
- declarations Enums
- declarations Property Hooks
- expressions Dynamic variable names
- expressions Exponentiation
- expressions Reserved Identifiers as Names
- expressions Unary op with assignment expressions
- expressions Capitalized logical operators
- expressions Reserved words as function calls
- expressions Scoped self call expressions
- expressions Symmetric array destructuring
- expressions Precedence of assignment, `or`, `xor`, and `and`
- expressions Associativity of conditional
- expressions Associativity of null-coalescence
- expressions Associativity of negation
- expressions Augmented assignment
- expressions Nested assignemnts
- expressions All binary op precedence levels
- expressions Concatenation precedence
- expressions Arrays
- expressions Anonymous functions
- expressions Throw expressions
- expressions Nullsafe operator
- expressions Match expressions
- expressions Arrow functions
- expressions Functions with named arguments
- expressions Precedence between concatenation and shift
- expressions Dynamic Class Constant
- interpolation no interpolated text
- interpolation interpolated text at beginning
- interpolation interpolated text at end
- interpolation interpolated text in middle
- interpolation short open tag: On
- interpolation short open tag: Off
- interpolation Single line php comment
- interpolation Single line comment without any content
- interpolation Closing tags before the first PHP tag
- interpolation Text ends in a less-than char
- literals Booleans
- literals Floats
- literals Integers
- literals Testing string scanner conformance
- literals Shell command
- literals Heredocs
- literals Nowdocs
- literals Unicode escape sequences
- statements If statements
- statements Alternative if statements
- statements While statements
- statements Alternative while statements
- statements For statements
- statements Switch statements
- statements Alternative switch statements
- statements Include statement
- statements Do-while statements
- statements Try statements
- statements Foreach statements
- statements Case insensitive keywords
- statements Accessing Constants
- string Complex: Variable access
- string Complex: Disallow space between { and $
- string Complex: PHP documentation tests
- string Simple: Variable access
- string Simple: Member and array access
- string Corner cases
- string Single quoted
- types Type names
- types Primitive types
- types Optional types
- types Union types
- types Mixed type
- types Static type

</details>

<details>
<summary>@lezer/python (47 cases)</summary>

**[`test/test-incremental.js`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/test/test-incremental.js)** (1)

- Incremental parsing doesn't reuse statements in the wrong body

**[`test/test-python.js`](https://code.haverbeke.berlin/lezer/python/src/commit/411ed29248c897877cec6f81e262057ff869db1d/test/test-python.js)** (46)

- expression Operator precedence
- expression Strings
- expression Raw string
- expression Bracketed continued string
- expression Format strings
- expression Nested quote types
- expression Lambda
- expression Member expressions
- expression Call expressions
- expression Collection expressions
- expression Comprehension expressions
- expression Yield expressions
- expression Unary expressions
- expression Await
- expression Newlines in brackets
- expression Too many commas in brackets
- expression Conditional expression
- expression Exponent is R-to-L associative
- statement Function definition
- statement Single-line function definition
- statement Return with no body
- statement Conditional
- statement Assignment
- statement For loops
- statement Try statements
- statement With statements
- statement Class definition
- statement Scope statements
- statement Decorators
- statement Small statements
- statement Import statements
- statement One-line small statements
- statement Nested bodies
- statement Empty and commented lines
- statement Script ending in a comment
- statement Escaped newlines
- statement Python 2 compatibility
- statement Require indentation on body
- statement Nested else
- statement Self not reserved
- statement Trailing whitespace in block
- statement Can handle tab indentation
- statement Parses match statements
- statement Type Params
- statement Type Definition
- statement Rest arg with type

</details>

<details>
<summary>@lezer/rust (217 cases)</summary>

**[`test/test-rust.js`](https://code.haverbeke.berlin/lezer/rust/src/commit/7ed8aa59756e9e4e159988830bac03878a77dca9/test/test-rust.js)** (217)

- additional-range-patterns Exclusive range pattern
- additional-range-patterns Exclusive range pattern with a path bound
- additional-range-patterns Upper-bounded exclusive range pattern
- additional-range-patterns Upper-bounded inclusive range pattern
- additional-range-patterns Exclusive range pattern in an if let condition
- array-element-attributes Attribute on an array element
- associated-type-bounds Associated type bound
- associated-type-bounds Generic associated type bound
- associated-type-definition-where Associated type where clause after its definition
- async-closures Async closure
- async-closures Async move closure
- async-closures Async closure with typed parameters and return type
- async Async function
- async Await expression
- async Async Block
- attribute-name-value-expressions Macro expression in an attribute value
- attribute-name-value-expressions Macro expression in an inner attribute value
- attribute-name-value-expressions Nested macro expression in an attribute value
- attributed-expression-statements Attributed expression statement
- attributed-expression-statements Attributed block statement
- attributed-expression-statements Attributed tail expression
- bracketed-macro-rules Bracketed macro definition
- cast-less-equal Less-than-or-equal comparison after a cast
- comments Block comments
- comments Nested block comments
- comments Line comments
- comments Repeated slashes in block comments
- const-blocks Const block in a constant initializer
- const-blocks Const block in a function
- const-parameter-defaults Literal const parameter defaults
- const-parameter-defaults Negative const parameter default
- const-parameter-defaults Identifier const parameter default
- const-parameter-defaults Block const parameter default
- const-trait-bounds Const bounds in generic parameters and where clauses
- const-trait-bounds Parenthesized const bounds
- const-trait-bounds Const bounds in impl Trait
- declarations Modules
- declarations Extern crate declarations
- declarations Function declarations
- declarations Const function declarations
- declarations Functions with abstract return types
- declarations Diverging functions
- declarations Extern function declarations
- declarations Use declarations
- declarations Variable bindings
- declarations Structs
- declarations Unions
- declarations Generic structs
- declarations Enums
- declarations Enums with values specified
- declarations Generic functions
- declarations Functions with mutable parameters
- declarations Functions with destructured parameters
- declarations Functions with custom types for self
- declarations Constant items
- declarations Static items
- declarations Static 'ref' items using lazy_static
- declarations Type aliases
- declarations Empty statements
- declarations Attributes
- declarations Inner attributes
- declarations Attributes and Expressions
- declarations Inherent Impls
- declarations Trait impls
- declarations Unsafe impls
- declarations Impls with default functions
- declarations Trait declarations
- declarations Trait declarations with optional type parameters
- declarations Unsized types in trait bounds
- declarations Macro invocations inside trait declarations
- declarations Associated Types
- declarations Higher-ranked types
- declarations Visibility modifiers
- declarations Function parameter names that match built-in type names
- declarations Where clauses
- declarations External Modules
- declarations Crate visibility
- declarations Greek letters in identifiers
- declarations Allows keywords in attributes
- declarations Attribute on the first generic parameter
- declarations Attributes on lifetime type and const parameters
- declarations Attributes on constrained and default type parameters
- declarations Nested Reference Type
- declarative-macro-items Declarative macro with parameters and visibility
- declarative-macro-items Declarative macro without parameters
- expressions Identifiers
- expressions Raw identifiers
- expressions Unary operator expressions
- expressions Reference expressions
- expressions Try expressions
- expressions Binary operator expressions
- expressions Grouped expressions
- expressions Range expressions
- expressions Assignment expressions
- expressions Compound assignment expressions
- expressions Type cast expressions
- expressions Call expressions
- expressions Array expressions
- expressions Tuple expressions
- expressions Struct expressions
- expressions Struct expressions with update initializers
- expressions If expressions
- expressions If let expressions
- expressions While let expressions
- expressions Match expressions
- expressions While expressions
- expressions Loop expressions
- expressions For expressions
- expressions Field expressions
- expressions Method call expressions
- expressions Index expressions
- expressions Scoped functions
- expressions Scoped functions with fully qualified syntax
- expressions Scoped functions with macros as types
- expressions Generic functions
- expressions Closures
- expressions Closures with typed parameteres
- expressions Unsafe blocks
- expressions Comma after a final block match arm
- expressions Commas between block match arms
- expressions Optional commas after block expressions
- extern-crate-self Extern crate self alias
- extern-crate-self Public extern crate self alias
- extern-crate-self Extern crate self alias inside a module
- extern-crate-underscore Underscore extern crate alias
- generic-associated-types Generic associated type
- generic-associated-types Generic associated type with a where clause
- higher-ranked-dyn-bounds Higher-ranked dyn bound
- higher-ranked-dyn-bounds Higher-ranked generic trait after dyn Trait
- higher-ranked-dyn-bounds Higher-ranked generic trait after impl Trait
- impl-trait-question-bounds Question-mark bound after impl Trait
- inferred-array-repeat-lengths Inferred array repeat length
- labeled-blocks Labeled block
- labeled-blocks Break with a value from a labeled block
- labeled-blocks Break from nested labeled blocks
- leading-or-patterns Leading bar in an or-pattern
- let-chains Boolean condition before a let chain
- let-chains Let condition in a match guard
- let-chains Let condition before a let chain
- let-else Let-else statement
- literals Integer literals
- literals Floating-point literals
- literals String literals
- literals Raw string literals
- literals Raw byte string literals
- literals Character literals
- literals Boolean literals
- literals Cooked C string literals
- macro-token-punctuation At, tilde, and percent tokens
- macros Macro invocation - no arguments
- macros Macro invocation - arbitrary tokens
- macros Macro definition
- macros Metavariables followed by colons in transcribers
- named-function-pointer-parameters Named and unnamed function pointer parameters
- named-variadic-parameters Named variadic in a foreign function declaration
- named-variadic-parameters Named variadic in a bare function pointer
- negative-const-arguments Negative numeric const arguments
- nested-generic-lifetimes Lifetime argument in a deeply nested generic type
- parenthesized-trait-bounds Parenthesized impl Trait bound
- parenthesized-trait-bounds Parenthesized generic and dyn bounds
- parenthesized-trait-bounds Parenthesized relaxed generic and where bounds
- parenthesized-trait-bounds Parenthesized relaxed associated type bound
- parenthesized-trait-bounds Parenthesized bound after dyn Trait
- parenthesized-trait-bounds Parenthesized higher-ranked bound after dyn Trait
- patterns Tuple struct patterns
- patterns Reference patterns
- patterns Struct patterns
- patterns Ignored patterns
- patterns Captured patterns
- patterns Or patterns
- precise-capturing-bounds Precise capturing bound
- raw-borrow-expressions Raw borrow expressions
- raw-lifetimes Raw lifetime using an Edition 2024 keyword
- safe-foreign-items Safety-qualified foreign functions and statics
- source-prefix Byte order mark and shebang
- source-prefix Inner attribute after whitespace
- struct-expression-turbofish Turbofish in a struct expression
- try-blocks Try block
- tuple-struct-field-initializers Tuple struct field initializer
- tuple-struct-field-initializers Attributed and reordered tuple struct field initializers
- tuple-struct-field-initializers Tuple struct field initializer with functional update
- type-alias-where-clauses Type alias where clause before equals
- type-alias-where-clauses Public type alias with a where clause
- type-alias-where-clauses Type alias with multiple where predicates
- types The unit type
- types Tuple types
- types Reference types
- types Raw pointer types
- types Generic types
- types Scoped types
- types Array types
- types Function types
- types Unsafe and extern function types
- types Trait objects
- types Type cast expressions with generics
- types Inferred local type
- types Nested inferred types
- types Inferred cast type
- types Inferred function parameter type
- underscore-assignments Underscore assignment
- underscore-assignments Underscore compound expression assignment
- underscore-use-aliases Underscore use alias
- underscore-use-aliases Public underscore use alias
- underscore-use-aliases Underscore alias in a nested use list
- unnamed-constants Unnamed constant
- unnamed-constants Repeated unnamed constants
- unnamed-constants Unnamed constant inside a block
- unsafe-attributes Unsafe attribute
- unsafe-foreign-blocks Unsafe foreign block in Edition 2024
- unsafe-foreign-blocks Unsafe extern function remains a function item
- whitespace U+000B
- whitespace U+000C
- whitespace U+0085
- whitespace U+200E
- whitespace U+200F
- whitespace U+2028
- whitespace U+2029

</details>

<details>
<summary>@lezer/sass (51 cases)</summary>

**[`test/test-css.js`](https://code.haverbeke.berlin/lezer/sass/src/commit/40ea285acf39d2db4b29c0ddff9f0e7bdeceb471/test/test-css.js)** (51)

- declarations Function calls
- declarations Calls where each argument has multiple values
- declarations Color literals
- declarations Numbers
- declarations Binary arithmetic operators
- declarations Strings
- declarations URLs
- declarations Important declarations
- declarations Comments right after numbers
- declarations Unfinished rule
- declarations Variable names
- sass Include
- sass Line comment
- sass Top level properties
- sass Interpolation
- sass Mixin
- sass Forward
- sass At-root
- sass Query At-root
- sass Control flow
- sass Indented 
- sass Comments in indented 
- sass Indented mixin 
- sass Use
- sass Map declaration
- sass Map declaration on a single line
- sass Map of maps
- selector Universal selectors
- selector Type selectors
- selector Class selectors
- selector Id selectors
- selector Attribute selectors
- selector Pseudo-class selectors
- selector Pseudo-element selectors
- selector Child selectors
- selector Descendant selectors
- selector Nesting selectors
- selector Sibling selectors
- selector The :not selector
- selector Suffixed Outer
- selector NestingSelector after selector
- selector Placeholder selector
- selector Placeholder selector after class selector
- statements Empty stylesheets
- statements Import statements
- statements Namespace statements
- statements Keyframes statements
- statements Media statements
- statements Supports statements
- statements Charset statements
- statements Other at-statements

</details>

<details>
<summary>@lezer/xml (15 cases)</summary>

**[`test/test-xml.js`](https://code.haverbeke.berlin/lezer/xml/src/commit/99f043a01c6a034573cafd47f9cf3338744fea5e/test/test-xml.js)** (15)

- tags Self-closing tag
- tags Regular tag
- tags Nested tag
- tags Attribute (double-quote)
- tags Attribute (apostrophe or single-quote)
- tags Multiple attributes (mixed quotes)
- tags Entities
- tags Invalid Entities
- tags Doctype
- tags Processing instructions
- tags Comments
- tags Mismatched tag
- tags Nested mismatched tag
- tags Mismatched tag with whitespace
- tags Cdata

</details>

<details>
<summary>@lezer/yaml (129 cases)</summary>

**[`test/test-yaml.js`](https://code.haverbeke.berlin/lezer/yaml/src/commit/07f32307efb7d4968b9e560d32bb110a1c7fccfd/test/test-yaml.js)** (129)

- basics Simple flow values
- basics Pairs
- basics Simple sequence
- basics Nested sequence
- basics Simple Mapping
- basics Semicolon in atom
- basics Explicitly Indented Block Literal
- spec Example 2.1 Sequence of Scalars (ball players)
- spec Example 2.2 Mapping Scalars to Scalars (player statistics)
- spec Example 2.3 Mapping Scalars to Sequences (ball clubs in each league)
- spec Example 2.4 Sequence of Mappings (players’ statistics)
- spec Example 2.5 Sequence of Sequences
- spec Example 2.6 Mapping of Mappings
- spec Example 2.7 Two Documents in a Stream (each with a leading comment)
- spec Example 2.8 Play by Play Feed from a Game
- spec Example 2.9 Single Document with Two Comments
- spec Example 2.10 Node for “Sammy Sosa” appears twice in this document
- spec Example 2.11 Mapping between Sequences
- spec Example 2.12 Compact Nested Mapping
- spec Example 2.13 In literals, newlines are preserved
- spec Example 2.14 In the folded scalars, newlines become spaces
- spec Example 2.15 Folded newlines are preserved for “more indented” and blank lines
- spec Example 2.16 Indentation determines scope
- spec Example 2.17 Quoted Scalars
- spec Example 2.18 Multi-line Flow Scalars
- spec Example 2.19 Integers
- spec Example 2.20 Floating Point
- spec Example 2.21 Miscellaneous
- spec Example 2.22 Timestamps
- spec Example 2.23 Various Explicit Tags
- spec Example 2.24 Global Tags
- spec Example 2.25 Unordered Sets
- spec Example 2.26 Ordered Mappings
- spec Example 2.27 Invoice
- spec Example 2.28 Log File
- spec Example 5.1 Byte Order Mark
- spec Example 5.3 Block Structure Indicators
- spec Example 5.4 Flow Collection Indicators
- spec Example 5.5 Comment Indicator
- spec Example 5.6 Node Property Indicators
- spec Example 5.7 Block Scalar Indicators
- spec Example 5.8 Quoted Scalar Indicators
- spec Example 5.9 Directive Indicator
- spec Example 5.12 Tabs and Spaces **[oracle failed]**
- spec Example 5.13 Escaped Characters
- spec Example 6.1 Indentation Spaces **[oracle failed]**
- spec Example 6.2 Indentation Indicators
- spec Example 6.3 Separation Spaces
- spec Example 6.4 Line Prefixes
- spec Example 6.5 Empty Lines
- spec Example 6.6 Line Folding
- spec Example 6.7 Block Folding
- spec Example 6.8 Flow Folding
- spec Example 6.9 Separated Comment
- spec Example 6.10 Comment Lines
- spec Example 6.11 Multi-Line Comments
- spec Example 6.12 Separation Spaces **[oracle failed]**
- spec Example 6.13 Reserved Directives
- spec Example 6.14 “YAML” directive
- spec Example 6.16 “TAG” directive
- spec Example 6.18 Primary Tag Handle
- spec Example 6.19 Secondary Tag Handle
- spec Example 6.20 Tag Handles
- spec Example 6.21 Local Tag Prefix
- spec Example 6.22 Global Tag Prefix
- spec Example 6.23 Node Properties
- spec Example 6.24 Verbatim Tags
- spec Example 6.26 Tag Shorthands
- spec Example 6.28 Non-Specific Tags
- spec Example 6.29 Node Anchors
- spec Example 7.1 Alias Nodes
- spec Example 7.2 Empty Content
- spec Example 7.3 Completely Empty Flow Nodes
- spec Example 7.4 Double Quoted Implicit Keys
- spec Example 7.5 Double Quoted Line Breaks
- spec Example 7.6 Double Quoted Lines
- spec Example 7.7 Single Quoted Characters
- spec Example 7.8 Single Quoted Implicit Keys
- spec Example 7.9 Single Quoted Lines
- spec Example 7.10 Plain Characters
- spec Example 7.12 Plain Lines
- spec Example 7.13 Flow Sequence
- spec Example 7.13 Flow Sequence
- spec Example 7.14 Flow Sequence Entries
- spec Example 7.15 Flow Mappings
- spec Example 7.16 Flow Mapping Entries
- spec Example 7.17 Flow Mapping Separate Values
- spec Example 7.18 Flow Mapping Adjacent Values
- spec Example 7.19 Single Pair Flow Mappings
- spec Example 7.20 Single Pair Explicit Entry
- spec Example 7.21 Single Pair Implicit Entries
- spec Example 7.23 Flow Content
- spec Example 7.24 Flow Nodes
- spec Example 8.1 Block Scalar Header
- spec Example 8.2 Block Indentation Indicator
- spec Example 8.4 Chomping Final Line Break
- spec Example 8.5 Chomping Trailing Lines **[oracle failed]**
- spec Example 8.6 Empty Scalar Chomping
- spec Example 8.7 Literal Scalar
- spec Example 8.8 Literal Content
- spec Example 8.9 Folded Scalar
- spec Example 8.10 Folded Lines
- spec Example 8.11 More Indented Lines
- spec Example 8.12 Empty Separation Lines
- spec Example 8.13 Final Empty Lines
- spec Example 8.14 Block Sequence
- spec Example 8.15 Block Sequence Entry Types **[oracle failed]**
- spec Example 8.16 Block Mappings
- spec Example 8.17 Explicit Block Mapping Entries
- spec Example 8.18 Implicit Block Mapping Entries
- spec Example 8.19 Compact Block Mappings
- spec Example 8.20 Block Node Types **[oracle failed]**
- spec Example 8.21 Block Scalar Nodes
- spec Example 8.22 Block Collection Nodes
- spec Example 9.1 Document Prefix
- spec Example 9.2 Document Markers
- spec Example 9.3 Bare Documents
- spec Example 9.4 Explicit Documents
- spec Example 9.5 Directives Documents
- spec Example 9.6 Stream
- spec Example 10.1 !!map Examples
- spec Example 10.2 !!seq Examples
- spec Example 10.3 !!str Examples
- spec Example 10.4 !!null Examples
- spec Example 10.5 !!bool Examples
- spec Example 10.6 !!int Examples
- spec Example 10.7 !!float Examples
- spec Example 10.8 JSON Tag Resolution
- spec Example 10.9 Core Tag Resolution

</details>
