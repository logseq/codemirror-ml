# codemirror-ml

An OCaml port of CodeMirror 6 for native OCaml and JavaScript via Melange. The
repository contains the build scaffold and portable runtime utilities. The
[specification](docs/specification.md) defines the scope. The
[parity matrix](docs/parity-matrix.md) tracks progress by package.

The [Lettera-like editor specification](docs/lettera-editor-specification.md)
defines the product built on the port and LUI.

## Development

### Toolchain

This repository is built and tested with the fixed Logseq OCaml toolchain:

- OCaml 5.5.2 (`ocamlc` and `ocamlopt`)
- opam CLI 2.6.1
- Dune 3.24.2
- Melange 7.0.1-55

Node.js 24 runs the Melange tests. js_of_ocaml is not used.

These versions are pinned as a set. Do not upgrade any of them independently.
Changing the toolchain requires explicit coordinated approval across the
affected Logseq OCaml repositories; after approval, refresh the repository's
lockfiles, CI lanes and caches, this documentation, and rerun the tests.

Concrete setup and check from a fresh checkout:

```sh
opam --version # must print 2.6.1
opam switch create . --no-install --yes \
  --packages=ocaml-base-compiler.5.5.2,dune.3.24.2,melange.7.0.1-55
opam install . --deps-only --with-test -y
bash tooling/check_toolchain.sh
```

The switch invariant holds the exact compiler and build tools, so subsequent
opam installs cannot float Dune or Melange. The check script verifies the
installed tool and package versions. CI runs the same check after dependency
installation and before builds.

```sh
opam exec -- dune build @all
opam exec -- dune runtest
opam exec -- dune build @melange-compile
opam exec -- dune build @melange-tests
```

`dune runtest` and `dune build @native-tests` run the native smoke and runtime
utility tests. `@melange-compile` emits JavaScript, and `@melange-tests` compiles
and runs the corresponding tests under Node.js. Run
`opam exec -- dune build @style-mod-perf` for the portable style registry
benchmark.

Install OCamlFormat 0.29.0 with `opam install ocamlformat.0.29.0`, then run
`opam exec -- dune build @fmt` to check formatting.

## Libraries

| Directory | Dune library | OCaml module | Build modes |
| --- | --- | --- | --- |
| `packages/state/` | `codemirror-ml.state` | `Codemirror_ml_state` | Native, bytecode, Melange |
| `packages/view/` | `codemirror-ml.view` | `Codemirror_ml_view` | Native, bytecode, Melange |
| `packages/crelt/` | `codemirror-ml.crelt` | `Crelt` | Native, bytecode, Melange |
| `packages/style-mod/` | `codemirror-ml.style-mod` | `Style_mod` | Native, bytecode, Melange |
| `packages/w3c-keyname/` | `codemirror-ml.w3c-keyname` | `W3c_keyname` | Native, bytecode, Melange |
| `platform/native/` | `codemirror-ml.native` | `Codemirror_ml_native` | Native, bytecode |
| `platform/melange/` | `codemirror-ml.melange` | `Codemirror_ml_melange` | Melange |

The state package is backend-independent. The view package depends on state,
and each platform adapter depends on the view package. Directories and library
names mirror upstream CodeMirror package boundaries.

## License

MIT, with upstream CodeMirror copyright notices in [LICENSE](LICENSE).
