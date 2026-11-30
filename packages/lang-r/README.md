# R language provider

The R provider exposes `Codemirror_ml_lang_r.r ()` and `r_language` through
`codemirror-ml.lang-r`. It uses the shared OCaml Lezer LR runtime and reports
highlight spans in UTF-16 code units. Consumers choose how to register R names,
MIME types, and file extensions.

The checked-in grammar is from [lezer-r 0.1.3] at
`015ac0788e214f600c3bd3a7d428c3c65f2651a8`. Its SHA-256 is
`d1bda7806afe014a5803a089877881611487cb807fd62304747e5d4a8f754414`.
The OCaml highlight selectors are adapted from its `src/highlight.js`.
See the MIT [license](LICENSE).

Syntax coverage follows this release. For example, the grammar omits certain
base R constructs such as the native pipe `|>` and the sequence operator `:`.
The parser recovers around unrecognized constructs.

Regenerate and check the committed OCaml descriptor from this directory.

```sh
npm ci
node generate.mjs
node generate.mjs --check
```

The locked Node.js dependencies are used for regeneration. Dune builds and
runs the provider directly from the OCaml source. Run the focused test from
the repository root with `dune runtest packages/lang-r/test`.

[lezer-r 0.1.3]: https://github.com/TravisYeah/lezer-r/tree/015ac0788e214f600c3bd3a7d428c3c65f2651a8
