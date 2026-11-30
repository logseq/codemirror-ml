# Handlebars language support

`codemirror-ml.lang-handlebars` provides
`Codemirror_ml_lang_handlebars.handlebars ()` with native HTML highlighting
between template constructs. Offsets use UTF-16. For standalone template tags,
use `Codemirror_ml_lang_handlebars.tag_language`.

The grammar comes from MIT-licensed
[@xiechao/codemirror-lang-handlebars 1.0.4](https://github.com/xiechao/lang-handlebars/tree/2fb5a13e1c2298bbca6cda67ab47b749b2ff9d7a).
It covers paths, helpers, comments, partials, and triple-brace expressions.
Triple-brace expressions are highlighted as a single span. The grammar still
parses expressions inside raw blocks and does not match helper block names.

To regenerate the checked-in OCaml parser tables, run at the repository root.

```sh
toolchain=$(mktemp -d)
npm install --prefix "$toolchain" --no-save --ignore-scripts \
  acorn@8.15.0 @lezer/generator@1.5.1 @lezer/lr@1.3.14 @lezer/common@1.2.0
node packages/lang-handlebars/generate.mjs "$toolchain"
node packages/lang-handlebars/generate.mjs "$toolchain" --check
```

The editor uses the OCaml Lezer parser and checked-in tables at runtime.
