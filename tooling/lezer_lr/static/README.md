# Pinned v14 LR grammar fixtures

The shared OCaml test deserializes the following official grammar tables in
both native and Melange. The asset bytes must match the SHA-256 in the
[language package inventory](../../../test/oracle/codemirror-language-packages.json).

| Grammar | Asset | Source commit |
| --- | --- | --- |
| WAST | `codemirror/lang-wast/wast.lr.json` | `3739cffcc59c4c0a443ef78329a2b281fe71ab7c` |
| Vue interpolation | `codemirror/lang-vue/vue.lr.json` | `50efb40d5a538b9397953b4eb51d94d984ab9efa` |
| YAML frontmatter | `codemirror/lang-yaml/frontmatter.lr.json` | `1a5b4f7d1e5692181aa55c2dbad94da07b8ed944` |
| JSON | `lezer/json/json.lr.json` | `a48f95d0d403b8b13f14d466216bf017dacd7a34` |
| Java | `lezer/java/java.lr.json` | `76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0` |
| Lezer grammar language | `lezer/lezer/lezer.lr.json` | `bd0f0b1b20eaebb680119865400a4b7f5c56602e` |

A reference parse uses the pinned `@lezer/lr` 1.4.13 and `@lezer/common`
1.5.7 npm modules from the release oracle. The 23 inputs include ten recovery
cases and two edits each run on a fresh parse and with mapped tree fragments.
Each golden records the visible tree in cursor order, including each node's
name, term ID, nesting depth, UTF-16 span, top/skipped/error flags, and
applicable serialized node properties. Strict parse expectations use the
reference parser's error position. Case definitions declare expected validity
so a misspelled valid example or an inert invalid example fails regeneration.
Both incremental cases require physical reuse of an unchanged tree.

JSON, Java, and Lezer each have one external property source
(`jsonHighlighting`, `javaHighlighting`, and `lezerHighlighting`). The oracle
uses the corresponding published parsers (1.0.3, 1.2.1, and 1.1.3) and
`@lezer/highlight` 1.2.5 to read tag names, modifiers, and ancestor selectors.
The OCaml test registers that data with a typed test-only node property and
compares the selected rule for each visible node. Highlight tag identity,
styling, and CodeMirror language wrappers are outside this fixture.

The Java cases exercise a method declaration and call with contextual tags,
and an incomplete field initializer. The Lezer cases exercise contextual rule
declarations and a missing grammar delimiter.

Vue cases cover the raw interpolation grammar. The HTML host and embedded
JavaScript require the Vue language wrapper. Frontmatter cases cover the
delimiters and the raw YAML/body spans. Inner YAML and Markdown parsing,
and bindings for the other assets in the inventory, require separate tests.
See [the corpus](cases.cjs) for the exact inputs and parser configurations.

## Reproduce or verify

Prepare the release oracle and assets as described in the
[language inventory README](../../lang_packages/README.md), using Node
24.21.0, npm 10.8.3, and the inventory-pinned Lezer generator 1.8.1.
Run the following commands from the repository root.

```sh
node tooling/lezer_lr/static/generate.cjs ../codemirror-language-oracle ../codemirror-lr-data
node tooling/lezer_lr/static/generate.cjs ../codemirror-language-oracle ../codemirror-lr-data --check
dune runtest test/upstream/lezer_lr/static
dune build @test/upstream/lezer_lr/static/melange-tests
```

The default generation command updates the checked-in OCaml fixture module.
The second command compares it byte for byte. The Dune tests consume the
checked-in module and need no prepared oracle. The native test needs no
JavaScript runtime.
