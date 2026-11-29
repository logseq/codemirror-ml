# Typed key benchmark

Run from the repository root. Each workload accepts the number of keys and
repetitions as arguments. Repeat the commands at 50,000 and 100,000 keys to
compare allocation per operation across sizes.

```sh
opam exec -- dune exec test/perf/typed_key/native_bench.exe -- 100000 20
opam exec -- dune build @typed-key-melange-compile
node --expose-gc test/perf/typed_key/melange_bench.cjs \
  _build/default/test/perf/typed_key/output/test/perf/typed_key/workload.js 100000 20
```

Both backends use the same OCaml workload. The create phase includes the
array holding the generated keys. The hit and miss phases project one
prepacked value per operation using the matching key or a distinct key.
Packing takes place outside the timed phases. A run checks every result.

Native allocation comes from `Gc.allocated_bytes`. Melange allocation is a V8
heap sampling estimate from a separate repeat of each phase, with a 4 KiB
sampling interval and collection of short-lived allocations. Throughput
depends on the host, runtime, GC and optimization state. Compare changes on
the same backend and host.

Identity comparison and payload projection perform constant work with a
bounded number of allocations per call. Key creation allocates a fresh object
identity and type witness and advances the bounded UID counter. Native domains
can retry a contended counter update. The allocator holds no table of prior
keys.
