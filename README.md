# codemirror-ml

An OCaml port of CodeMirror 6 for native OCaml and JavaScript via Melange. The
repository currently contains the build and smoke-test scaffold. Editor behavior,
platform adapters, and upstream conformance tests are pending. The
[specification](docs/specification.md) defines the scope. The
[parity matrix](docs/parity-matrix.md) tracks progress by package.

## Development

CI uses OCaml 5.5.0, opam, and Node.js 24. Node.js is needed for the Melange
runtime smoke test.

```sh
opam install . --deps-only --with-test
opam exec -- dune build @all
opam exec -- dune runtest
opam exec -- dune build @melange-compile
opam exec -- dune build @melange-tests
```

`dune runtest` and `dune build @native-tests` both run the native Alcotest
smoke suite. `@melange-compile` emits JavaScript, and `@melange-tests` compiles
and runs the generated program under Node.js. The smoke tests compile the
shared library entry points and the corresponding adapter.

Install OCamlFormat 0.29.0 with `opam install ocamlformat.0.29.0`, then run
`opam exec -- dune build @fmt` to check formatting.

## Libraries

| Directory | Dune library | OCaml module | Build modes |
| --- | --- | --- | --- |
| `packages/state/` | `codemirror-ml.state` | `Codemirror_ml_state` | Native, bytecode, Melange |
| `packages/view/` | `codemirror-ml.view` | `Codemirror_ml_view` | Native, bytecode, Melange |
| `platform/native/` | `codemirror-ml.native` | `Codemirror_ml_native` | Native, bytecode |
| `platform/melange/` | `codemirror-ml.melange` | `Codemirror_ml_melange` | Melange |

The state package is backend-independent. The view package depends on state,
and each platform adapter depends on the view package. Directories and library
names mirror upstream CodeMirror package boundaries.

## License

MIT, with upstream CodeMirror copyright notices in [LICENSE](LICENSE).
