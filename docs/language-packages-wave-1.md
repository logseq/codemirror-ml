# First official language packages

This slice ports the pinned `@codemirror/lang-json`, `@codemirror/lang-java`,
`@codemirror/lang-lezer`, and `@codemirror/lang-wast` packages. The
[language inventory](../test/oracle/codemirror-language-packages.json) fixes
the CodeMirror wrappers, grammar sources, exported bindings, and Lezer asset
hashes. The [release oracle](../test/oracle/codemirror-upstream-manifest.json)
records their upstream test registrations.

## Generated parser integration

The inventory tool produces version-14 LR assets. A second generation step
verifies the pinned hash and emits a `Parser_data` OCaml module with a typed
`Lezer_lr.Parse.spec` constructor. Keep tables encoded until the owning
parser initializes. Preserve ordered top rules, tokenizers, dispatch data,
and node properties. Generated constructors explicitly require the OCaml
property sources that the assets reference. Table code and package code
remain separate. The generated source is checked in and builds without a
JavaScript toolchain on native.

The raw JSON, Java, and Lezer grammar parsers belong to `lezer/json`,
`lezer/java`, and `lezer/lezer`. The WAST grammar belongs to
`packages/lang-wast`. Attach each upstream style rule at its original
parser or wrapper layer using typed Lezer Highlight tags, including
contextual selectors and modifiers. Share immutable parser tables when
constructing the corresponding editor languages.

## Editor integration

Each CodeMirror package exposes its named LR language and language-support
constructor through a typed OCaml interface. Use the production
`Codemirror_ml_language.Language.Lr_language` and
`Language.Support` APIs. Attach syntax indentation and folding as node
properties, and use shared language-data keys for comment tokens,
close brackets, and indentation triggers. Positions and diagnostics use
UTF-16 code units. Comment commands read the same State key used by the
language providers. Close-bracket configuration is available for the shared
bracket-completion extension.

JSON also exposes its opt-in parse linter. It scans the document text
without building the JSON value and reports the first syntax error. Its
position and message follow the pinned Node/V8 oracle, including quoted
offsets interpreted by the upstream wrapper.

## Verification

Run all runnable upstream registrations on their applicable targets. For
packages with zero upstream registrations, exercise the production
extension and parser, compare pinned reference behavior, and state that
these are supplemental checks. Verify the generated assets byte for byte
and run the native and Melange suites. Record verified per-package
coverage and any remaining gaps in the parity matrix and coverage ledger.
