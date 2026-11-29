# Chunk update benchmark

Run the benchmarks from the repository root.

```sh
opam exec -- dune build @merge-perf-native
opam exec -- dune build @merge-perf-melange
```

To rerun the executable and Node program without alias caching:

```sh
opam exec -- dune exec test/perf/merge/native_main.exe
opam exec -- dune build @merge-perf-compile
node _build/default/test/perf/merge/output/test/perf/merge/node_main.js
```

The benchmark compares a localized, same-width edit in A with a full chunk
build on 2,000- and 20,000-line documents. Documents and change descriptors are
prepared before measurement. Both operations slice through zero-copy
`Utf16.sub`, and the fixture counts the input units and slice calls.

Each runtime checks that the incremental result agrees with a full build, that
both unaffected chunks retain physical identity, and that the slice volume
stays bounded for three edit positions at both document sizes. It reports
throughput for the middle edit and native OCaml allocation measured with
`Gc.allocated_bytes`. Timing and allocation are observations. The stable checks
use deterministic work counts and chunk identity.
