# Lezer JavaScript parser

This package ports `@lezer/javascript` 1.5.7 at
`779f6a9fbb302df49457a0e8c58bc7ff14b7ee14`. The generated v14 descriptor
supplies the grammar, term IDs, syntax props, and static word specializers.
The handwritten modules mirror upstream's tokenizers and highlight rules.

The public library is `codemirror-ml.lezer_javascript`. Its
`Lezer_javascript.parser` value defaults to `Script`. Configure it with
`Lezer_lr.Parse.configure` to select dialects `"jsx"`, `"ts"` or
`"ts jsx"`, or set the top rule to `"SingleExpression"` or
`"SingleClassItem"`. Configuration and incremental parsing use the shared
Lezer LR runtime, with UTF-16 source positions and shared immutable tables.

The newline tracker is non-strict and preserves the previous state across
horizontal whitespace and comments. External tokenizers implement
automatic semicolon insertion, newline-sensitive operators and indexed
types, optional chaining lookahead, and JSX start-tag disambiguation.
Highlight selectors and their order follow the pinned source.

Native and Melange run the six upstream parser suites, preserving their
fixtures, strict and recovery modes, and dialect selections. The test
corpus also checks UTF-16 spans from the pinned JavaScript reference.
Separate checks cover alternate top rules, highlighting spans and reuse
of unchanged syntax nodes after editing a 2,000-line script.

From the repository root, regenerate or check the test corpus using the
prepared language oracle workspace and pinned source checkout:

```sh
node test/upstream/lezer_javascript/generate_cases.mjs \
  ../codemirror-language-oracle ../codemirror-lezer-sources/javascript --check
```

Omit `--check` to regenerate the corpus.
