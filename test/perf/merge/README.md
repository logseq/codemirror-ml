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

The benchmark compares a same-width edit in A with a full chunk build on
2,000- and 20,000-line documents. It runs the production State rope and a
generic adapter instrumented to count slices and input units. Documents and
change descriptors are prepared before measurement.

Both variants check that the incremental result equals a full build and
that both unaffected chunks retain physical identity at three edit positions
per size. The instrumented adapter passes 4,002 UTF-16 units in two slices
for all six incremental edits. A full build reads both documents.

A second workload replaces one unit in the middle of a 32,768- or
1,048,576-unit line in B. Both runtimes check full-build equivalence and the
whole line's chunk bounds. The native run also asserts that one incremental
update allocates less than 64 KiB, which catches materialization of the whole
line during line-boundary lookups. Allocation uses `Gc.allocated_bytes`.

The same aliases exercise a localized transaction through each production
Merge view on two 20,000-line documents. They count UTF-16 input units with
the public diff override and require at most 4,002 units per dispatch.
They also require physical reuse of the two chunks outside the edit window.

Example production State rope measurements on Apple arm64 with OCaml 5.5
and Node 24.21. Timing is observational.

| Workload | Native update | Node update | Native allocation per update |
| --- | ---: | ---: | ---: |
| 2,000 lines | 27.83 µs | 133.89 µs | 28,088 B |
| 20,000 lines | 27.13 µs | 134.57 µs | 28,408 B |
| 32,768-unit line | 20.22 µs | 136.37 µs | 15,976 B |
| 1,048,576-unit line | 20.37 µs | 126.89 µs | 16,376 B |

The 20,000-line full build took 41.0 ms in native OCaml and 176.8 ms in Node.
