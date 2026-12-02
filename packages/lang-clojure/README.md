# Clojure reader language support

Link the Dune library `codemirror-ml.lang-clojure` and pass
`Codemirror_ml_lang_clojure.clojure ()` to the editor's language support
configuration. Clojure, ClojureScript, and EDN share the reader parser. Hosts
can route their language identifiers and file extensions to the same entry
point. This provider applies syntax highlighting to reader forms during
editing and does not validate dialect-specific restrictions.

The OCaml parser tables come from Nextjournal's ISC-licensed
[Lezer Clojure grammar][grammar]. This snapshot includes the upstream
escaped-string fix. The highlighting configuration draws on
[@nextjournal/lang-clojure 1.0.0][highlighting]. See
[`LICENSE.nextjournal`](LICENSE.nextjournal).

The generator widens Nextjournal's symbol and keyword rules beyond U+10FF
to match Logseq's Web token boundaries for names such as `全map` and `🚀map`.
Unicode whitespace still separates tokens, including U+FEFF as in the Web
mode. Reader tags and Java constructor names use the original rules.

## Regenerate

Run from the repository root with Node 24.21.0 and npm. Use a disposable
workspace for the pinned generator and the grammar.

```sh
workspace="$(mktemp -d)"
npm install --prefix "$workspace" --no-save --ignore-scripts \
  acorn@8.19.0 @lezer/generator@1.8.1 @lezer/common@1.5.7 @lezer/lr@1.4.13
curl -fsSL \
  https://raw.githubusercontent.com/nextjournal/lezer-clojure/519ed9717a679b92634def85c98a03ef4864ab82/src/clojure.grammar \
  -o "$workspace/clojure.grammar"
node packages/lang-clojure/generate_parser.mjs "$workspace" "$workspace/clojure.grammar"
```

Append `--check` to verify the current tables byte for byte. Dune uses the
checked-in OCaml and requires no generator or JavaScript engine for native
builds and highlighting.

[grammar]: https://github.com/nextjournal/lezer-clojure/blob/519ed9717a679b92634def85c98a03ef4864ab82/src/clojure.grammar
[highlighting]: https://github.com/nextjournal/lang-clojure/blob/2c8b207cfe3d99fb76046c65f8028af336182f0a/src/clojure.ts
