# Unicode verification and benchmarks

`dune runtest` and `dune build @melange-tests` run the same Unicode fixtures.
The CodeMirror differential runner also compares the pinned upstream npm
packages and Node's Unicode 17.0 normalization and lowercase with both ports.
It checks default simple fold against the pinned Unicode data and verifies
each mapped pair using ECMAScript Unicode-mode regular expressions.

Fetch `UnicodeData.txt`, `SpecialCasing.txt`, `DerivedCoreProperties.txt`,
`CaseFolding.txt` and `NormalizationTest.txt` from the
[Unicode 17.0.0 UCD](https://www.unicode.org/Public/17.0.0/ucd/) into a single
directory. The generator and runner check SHA-256 hashes for their inputs.
From the repository root, with Node 24.21.0 and the OCaml dependencies installed:

```sh
npm install --prefix /tmp/codemirror-unicode-npm --ignore-scripts \
  @codemirror/state@6.7.6 @marijn/find-cluster-break@1.0.4
opam exec -- dune build @all @melange-tests
node test/unicode/oracle/differential.mjs /path/to/ucd /tmp/codemirror-unicode-npm
```

To regenerate the packed tables:

```sh
python3 src/unicode/tools/generate_data.py /path/to/ucd > src/unicode/ucd_data.ml
opam exec -- ocamlformat --inplace src/unicode/ucd_data.ml
```

Run the native benchmark with
`opam exec -- dune exec test/unicode/bench/bench_unicode.exe`.
It measures process CPU time and OCaml allocation after input setup. Example
results from OCaml 5.5.0 on a virtual Apple M4 Pro:

| Operation | Million input units/s | Allocated bytes/input unit |
| --- | ---: | ---: |
| Indexed read on 1 Mi UTF-16 units | 163 | 0 |
| 32-unit view on 1 Mi UTF-16 units | 164 | 56 per view |
| Traverse 10,000 regional indicators with a fresh view | 34.1 | 40 |
| Traverse 40,000 regional indicators with a fresh view | 34.9 | 40 |
| NFKD on mixed text | 13.3 | 51.2 |
| Lowercase on mixed text | 13.1 | 28 |
| Lowercase on already-lowercase ASCII | 181 | 0 |
| UTF-8 decoding on mixed text | 421 | 2.87 per input byte |
| UTF-8 encoding on mixed text | 110 | 9.30 |

A slice shares the source backing in constant time. Use `Utf16.compact` when
materializing a short, long-lived view whose source should be released.
Materializing a partial view copies only its visible units. Concatenation
copies the supplied units into a single packed result in linear time.

Grapheme navigation memoizes one regional-indicator range per immutable view.
A first lookup inside a long run can scan back to its start. Sequential
navigation reuses the known prefix, and a new slice starts with an empty cache
so indicator pairing uses the slice's own start. Interleaving lookups in
different runs of the same view can evict the cached range. Measurements above
cover native CPU time and allocation. Node runs the differential checks.
