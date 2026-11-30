# Django and Tornado template highlighting

Link `codemirror-ml.lang-django-tornado` and call
`Codemirror_ml_lang_django_tornado.django ()` or `tornado ()`. Both use the
native HTML parser for template text and accept an optional `~base`. The
`django_language` and `tornado_language` values expose template-only parsing.

The grammar and native mixed parser follow the text-overlay design of
[@codemirror/lang-jinja 6.0.1](https://code.haverbeke.berlin/codemirror/lang-jinja/src/commit/e317d9b9da2ab0e04ad8f181348870ca44c18e1c).
The dialect vocabularies are based on [CodeMirror 5.65.18](https://github.com/codemirror/codemirror5/tree/5.65.18/mode).

- Django styles dotted properties and indexes, pipe filters (including custom
  names), colon arguments, and both inline and directive-delimited comments.
- Tornado styles its own directives, including `module`, `apply`, `raw`,
  and the generic `end`. Expressions distinguish literals, names, operators,
  and punctuation, and escaped template openings stay in the HTML overlay.

This is a highlighting grammar. It recognizes individual directives, does
not validate block pairing, and does not parse full Python expressions.
Django `verbatim` directives are styled as tags, as in CodeMirror 5.

To regenerate or verify the checked-in OCaml tables, run at the repository root.

```sh
toolchain=$(mktemp -d)
npm install --prefix "$toolchain" --no-save --ignore-scripts \
  acorn@8.15.0 @lezer/generator@1.5.1 @lezer/lr@1.3.14 @lezer/common@1.2.0
node packages/lang-django-tornado/generate.mjs "$toolchain"
node packages/lang-django-tornado/generate.mjs "$toolchain" --check
```
