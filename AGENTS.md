# Repository guidance

- Read [the specification](docs/specification.md) before changing editor behavior.
- Use English for code, comments, tests, and documentation.
- Match the upstream TypeScript source and tests at the revisions in the
  [parity matrix](docs/parity-matrix.md). Track ported tests and document any
  approved divergence in the matrix.
- Give public modules explicit `.mli` contracts. Use OCaml types to enforce
  invariants, keep implementation details private, and use `Result.t` for
  recoverable failures.
- Keep the shared core and view model independent of browser and native UI
  runtimes. Place runtime-specific code under the corresponding adapter in
  `platform/`.
- Preserve UTF-16 offset semantics at public editor boundaries.
- Keep compiler warnings enabled and avoid unsafe casts such as `Obj.magic`.
- Include upstream attribution in closely ported source files.
- Run `dune build @all`, `dune runtest`, and `dune build @melange-tests`
  before pushing changes.
