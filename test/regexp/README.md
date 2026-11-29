# ECMAScript RegExp differential tests

Run the same OCaml driver on native and Melange with the fixtures in this
directory. The driver exercises the public `Codemirror_regexp` module. Each
failure reports the case, pattern code units, flags, operation and differing
result. Both backends compare against the same JavaScript expectations.

Regenerate and verify the checked-in fixtures from the repository root using
Node.js 24. The reference was generated with Node.js 24.21.0 (V8 13.6,
Unicode 17.0).

```sh
node test/regexp/generate_fixtures.mjs > test/regexp/regexp_fixtures.ml
git diff --exit-code -- test/regexp/regexp_fixtures.ml
```

Review fixture changes against the JavaScript semantics. Regenerate fixtures
only when the corpus or the oracle baseline changes.

The generator uses built-in `RegExp`, `String.prototype.matchAll` and
`String.prototype.replace`. Patterns, subjects, group names, replacements and
replacement results are stored as integer arrays of UTF-16 code units. This
preserves unpaired surrogates and embedded NULs. The emitted OCaml source is
portable across both compilers. Running the compiled native test requires no
Node.js or npm packages.

The oracle adds `d` for match indices when needed and checks rejection using
the original flags. The `exec` cases use ECMAScript's raw `lastIndex`.
The `find_all` cases use `matchAll` with `g` in addition to the original flags,
which models scanning from the requested offset and preserves `y` for sticky
matches. The `replace` cases cover JavaScript string substitution. CodeMirror
search applies its own cursor bounds and replacement rules above this API.

Run the native driver with `dune runtest test/regexp` and the Melange driver
with `dune build @test/regexp/melange-tests`. Both also run under the
repository-wide aliases. Both exercise UTF-16 values sliced from a padded
backing array so the fixtures verify view offsets and boundaries.

Both backends use the same Node expectations for all 641 checks. The
regressions include zero-width search and replacement inside UTF-16 pairs,
Unicode set case folding, 32,767 captures and rejection of one extra capture,
long supplementary group names, and deeply nested groups, counted
repetitions and Unicode sets. See the
[compatibility notes](../../src/regex/README.md) for resource limits and
known differences outside the fixture set.
