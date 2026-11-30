# Twig language support

`codemirror-ml.lang-twig` provides the native and Melange
`Codemirror_ml_lang_twig.twig ()` language support. Use
`twig ~base:(Codemirror_ml_lang_html.html ()) ()` to highlight HTML between
Twig constructs. The parser and optional overlay use UTF-16 positions.

The grammar and highlight selectors come from
[@ssddanbrown/codemirror-lang-twig 1.1.1](https://codeberg.org/danb/codemirror-lang-twig/src/commit/c989fd4f45964eb7e778a65963b1c0d323bafce2).
The generated tables match the npm release. The provider follows that grammar's
highlighting scope, including the upstream treatment of verbatim blocks.

To regenerate from the checked-in grammar with the pinned development tools,
run these commands at the repository root.

```sh
toolchain=$(mktemp -d)
npm install --prefix "$toolchain" --no-save --ignore-scripts \
  acorn@8.15.0 @lezer/generator@1.8.1 @lezer/lr@1.4.13 @lezer/common@1.5.7
node packages/lang-twig/generate.mjs "$toolchain"
node packages/lang-twig/generate.mjs "$toolchain" --check
```

The editor runtime uses the checked-in OCaml tables and the native Lezer
implementation. The development tools are only needed to regenerate tables.
