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

On Apple arm64 with OCaml 5.5 and Node 24.21, each one-unit replacement
passed 4,002 UTF-16 input units to the diff at both sizes. On the larger
fixture the full build passed 1,639,998 units. Native allocation was 3,112
bytes per update at both sizes and 5,743,612 bytes per large full build.
For the larger fixture, the update took 12.6 µs in native OCaml and
11.2 µs in Node. A full build took 27.3 ms and 22.7 ms, respectively.
A separate Node V8 heap sampling pass on the same fixture estimated
roughly 5.7 kB per update at both sizes and 5.75 MB per large full build.
The sampling pass used the
Node inspector with 4,096-byte sampling intervals and included objects
collected by the minor and major garbage collectors.
