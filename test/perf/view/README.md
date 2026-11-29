# View performance benchmarks

Run from the repository root with the project's opam switch and Node 24.
Both runners emit CSV.

```sh
opam exec -- dune exec --profile release ./test/perf/view/view_perf.exe --

opam exec -- dune build --profile release @view-perf-melange-compile
node --expose-gc test/perf/view/run_melange.cjs \
  _build/default/test/perf/view/melange-output/test/perf/view/view_perf_melange.js
```

Append `--case NAME` to run one workload. Use `--size N` to select a listed
size and `--iterations N` to override the batch length. For example, the
following command runs a longer native sample at all three materialized
document sizes.

```sh
opam exec -- dune exec --profile release ./test/perf/view/view_perf.exe -- \
  --case apply_materialized --iterations 100000
```

| Workload | Sizes | Operations per size | One operation |
| --- | --- | --- | --- |
| `apply_sparse` | 16,384 / 65,536 / 262,144 lines | 30,000 each | Insert one UTF-16 code unit into an estimated gap |
| `apply_materialized` | same lines | 30,000 each | Insert one UTF-16 code unit into an already measured line |
| `measure_sparse` | same lines | 20,000 each | Measure 16 consecutive lines inside an estimated gap |
| `measure_materialized` | same lines | 20,000 each | Update the heights of 16 already measured lines |
| `block_at_materialized` | same lines | 100,000 each | Look up one block by its vertical coordinate |
| `decoration_dense_overlap` | 256 / 1,024 / 4,096 ranges | 300 / 30 / 3 | Construct one set from reverse-ordered marks that all overlap |
| `decoration_point_sweep` | 16,384 / 131,072 / 1,048,576 ranges | 30,000 each | Iterate a fixed window of 16 widgets spaced eight code units apart |
| `decoration_multilayer_sweep` | 16 / 64 / 256 layers | 3,000 each | Iterate the same number of widgets with many point layers outside the viewport |

The document adapter models lines of 80 UTF-16 code units and a one-unit
newline using arithmetic, so preparing the edited version requires constant
space. A sparse fixture has one measured anchor every 1,024 lines. A
materialized fixture has every line measured. Heightmap and single-layer
sweep windows start just past three quarters of their inputs. Each operation
starts from the same prepared input and the runner retains the latest result.
Fixture construction, warmup and the initial collection are outside the
measured batches. Dense overlap prepares the input list in advance and
measures the set construction.

The multi-layer sweep builds one set from 16 disjoint bands, with eight on
either side of a fixed 128-code-unit viewport. The inclusive replacement
ranges within each band all overlap, creating 16, 64, or 256 shared layers
across the bands. Each sweep returns 16 points and 17 text spans from the
viewport at every scale. The set contains 272, 1,040, or 4,112 ranges in total.
This measures the cost of finding and merging visible events in the presence
of many off-screen point layers. Run it with `--case decoration_multilayer_sweep`.

Native throughput uses elapsed wall-clock time. Allocated bytes per operation
come from the delta of the OCaml runtime's cumulative `Gc.allocated_bytes`
counter divided by batch length. The delta includes constant measurement
overhead per batch.

Melange throughput uses Node's monotonic `performance.now()` with the
profiler off. A separate pass estimates V8 heap allocation from
`HeapProfiler.startSampling` and `HeapProfiler.stopSampling`. It sums the
reported sample weights at a 16 KiB sampling interval with objects collected
by both minor and major GC included. The estimate covers V8 heap allocations
and includes any sampled inspector overhead during the interval. It varies
with sampling, JIT behavior, and garbage collection. It measures neither
retained heap size nor off-heap memory. Inspect the `allocation_samples`
column and increase iterations when the sample is small.

`allocation_growth_vs_smallest` divides the current bytes per operation by
the smallest size's result for the same workload and runtime. Run all sizes
to obtain the ratio. The local workloads keep the edited or queried window
fixed, so the ratio exposes allocation growth as total input size increases.
Dense overlap intentionally increases the number of input marks per operation.
Compare repeated runs on the same runtime and machine. Increase iterations
for very short batches. The runners apply no pass/fail thresholds.
