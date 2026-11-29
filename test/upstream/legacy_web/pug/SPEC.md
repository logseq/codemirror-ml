# Pug legacy mode

The reference is `mode/pug.js` at legacy-modes commit
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7` and the byte-identical published
`@codemirror/legacy-modes@6.5.5` source.

- Expose `Pug.pug` with abstract state. Match the raw tokenizer's styles and
  UTF-16 positions, with the shared stream driver's default token merging,
  blank-line behavior, and absent language metadata and indentation hooks.
- Preserve ordered rule selection. Distinguish JavaScript line, expression
  argument, interpolation, each binding, attribute and rest-of-line handling.
  Tokenize embedded JavaScript through the shared JavaScript legacy mode.
  Compile Pug's regular expressions once and reuse one prepared UTF-16 input
  per line for all sticky matches, including boundary retries.
- Reprocess an attribute boundary after the embedded tokenizer has inspected
  it, including the JavaScript state mutations made by that inspection.
  Recognize nesting, quoted values, comma separation and whitespace separation.
  Upstream probes accumulated attribute values with its host's ECMAScript
  function-body parser. The OCaml mode must detect boundaries without a
  JavaScript runtime, and record any differences from that probe.
- Preserve observable upstream quirks. In particular, plain `include` takes
  priority over filtered include, indented text after a filter has no special
  tokenizer, inline pipe text consumes interpolation-looking text, and a
  copied state drops the pending dynamic mixin continuation.
- Compare pinned Node oracle snapshots on native and Melange, including a raw
  no-progress retry, copy forks, multiline state, UTF-16 ranges, and the absence
  of indentation and electric metadata. The pinned package has no Pug suite.

## Attribute probe coverage

The recognizer tracks expression boundaries, delimiter nesting, and lexical
continuations without retaining the accumulated attribute source or reparsing
it at each possible boundary. It is not a full ECMAScript parser. For example,
the upstream probe rejects `p(a=-x ** 2 b=1)` and leaves `b` in the JavaScript
value, while the OCaml mode considers the prefix complete and styles `b` as
an attribute. Other ECMAScript grammar and early-error checks, such as invalid
regular-expression patterns or function bodies, may also differ.

## Reproduce fixtures

From the repository root, using Node 24 and OCamlFormat 0.29.0:

```sh
npm install --prefix /tmp/pug-oracle --save-exact \
  @codemirror/language@6.13.1 @codemirror/legacy-modes@6.5.5
node test/upstream/legacy_web/pug/generate_fixtures.mjs /tmp/pug-oracle \
  | opam exec --switch=5.5.0 -- ocamlformat --impl \
      --name test/upstream/legacy_web/pug/pug_fixtures.ml - \
  > test/upstream/legacy_web/pug/pug_fixtures.ml
```
