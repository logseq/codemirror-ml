# CodeMirror ML performance benchmark conventions

This harness implements the measurement contract for [specification §6.7](specification.md#67-performance-and-memory-requirements).
All workloads use the same OCaml runner in native and Melange builds. The
runtime adapters supply monotonic time, allocation counters where available,
and optional post-collection heap measurements.

## Workload contract

- A case has a stable name, an input size, and a size unit. Each sample builds
  a fresh state in `prepare`. `run state ~iterations` executes exactly that
  many logical operations. Keep setup, data generation, traversal for
  diagnostics, and output outside `run` unless they are the operation under test.
- `observe` returns a deterministic checksum and optional integer work
  counters. It runs after the batch, outside timing, and may inspect sharing.
  Use domain counters such as rescanned code units, reparsed nodes, or
  retained versions to diagnose work independently of runtime speed.
- Warmup runs on a disposable state. Each timed sample gets its own state.
  The optional retention pass uses another fresh state and performs the same
  batch, with full collections before and after. Keep the intended roots
  reachable from the workload state and let temporary roots go out of scope inside
  `run`. Keep datasets, reference snapshots, and iteration counts consistent
  across measurements.
- Use the deterministic ASCII document and range generators for repeatable
  large inputs. ASCII makes byte offsets and UTF-16 code-unit positions
  agree. Use the feature package's lossless UTF-16 fixtures when benchmarking
  Unicode-specific paths.
- Run localized workloads at geometrically increasing sizes with a fixed
  amount of edited text, ranges, or viewport movement per operation. For
  scanning workloads, report the full input size and expect it to affect
  cost. For history growth, label the dimension being varied and state
  whether old versions are intentionally held.
- To measure sharing, capture roots and visit reachable heap nodes from each
  root. Count each identity once per root, even for DAGs. The key supplied by
  the workload only buckets candidates; physical identity determines sharing.
  Use a stable identity-derived key when available to avoid collision-heavy
  traversals. Inspect both absolute counts and the fraction of resulting nodes that
  were shared. If observing sharing requires holding a version that would
  normally be released, use a separate named case to measure retention.

| Feature | Suggested measured operation | Diagnostic work counter |
| --- | --- | --- |
| Editing | Apply a localized insert, delete, or replacement | New and shared document nodes |
| Selection and range mapping | Map existing ranges through a change | Visited ranges and rebuilt nodes |
| Search | Advance to a match or scan to exhaustion | Scanned UTF-16 code units and matches |
| Parsing and highlighting | Reparse and highlight after a local edit | Reparsing work and reused nodes |
| Viewport updates | Scroll a fixed viewport or apply an edit near it | Rebuilt heightmap and layout nodes |
| Undo history | Append distinct history events and exercise undo | Retained events and document nodes |

## Reporting and comparisons

The runner writes schema-versioned JSON Lines, with one record for each
case and input size. A record includes backend, input size and unit, iteration and
warmup counts, raw time and allocation samples, one post-GC retention result
when requested and available, and work diagnostics. Use separate baseline
reports for each backend and match workload, sample configuration, runtime,
hardware, and build profile for comparisons.

Native allocation uses OCaml's minor plus major words minus promoted words,
converted to bytes. Run workloads on one OCaml domain for this counter.
Allocated bytes include a small fixed counter and clock overhead per batch.
Native retention measures major-heap live words after full collection.
Node reports V8's used heap after forced collection when
`--expose-gc` is set. Node allocation is unavailable through these probes,
so allocation is null and workload counters provide portable work proxies.
Heap measurements describe the process, include runtime noise, and exclude
external buffers and native resources. Small signed deltas are expected.

Divide `iterations` by `elapsed_seconds` for operations per second and use the
largest-to-smallest time-per-operation ratio for changes in scaling. Use loose, explicit thresholds
on controlled machines. Deterministic counters and sharing checks are better
gates for structure reuse. A benchmark complements the feature's behavioral
tests.

## Run the harness

The initial registry contains only `harness/smoke`, a harness verification
fixture over ASCII buffers. Its measurements verify the runner and runtime
probes. Feature performance baselines begin when real editor APIs are registered.
Run these commands in the pinned repository toolchain (OCaml 5.5.2, opam 2.6.1,
Dune 3.24.2, Melange 7.0.1-55) documented in the root README; do not upgrade it
independently.

```sh
opam exec -- dune build @perf-check

opam exec -- dune exec --profile release ./test/perf/native/main.exe -- \
  --case harness/smoke --iterations 100000 --warmup 20000 --samples 7 --retention > native.jsonl

opam exec -- dune build --profile release @perf-melange
node --expose-gc _build/default/test/perf/node/output/test/perf/node/main.js \
  --case harness/smoke --iterations 100000 --warmup 20000 --samples 7 --retention > node.jsonl
```

Omit `--case` to run the whole registry, or add `--size N` for one size.
`--help` lists all options and defaults. Increase the batch size if timers
round elapsed times to zero. For repeatable baselines, record the revision,
OCaml or Node version, profile, and host alongside each report.

## Add a feature benchmark

1. Add a module under `test/perf/cases` (for example, `editing.ml`) with an
   interface exporting `val cases : Codemirror_perf.Bench.case list`. Add the
   feature's dual-mode Dune library to the `libraries` field of
   `test/perf/cases/dune` (for example, `codemirror-ml.state`).
   If it needs a Dune virtual library, link the matching backend implementation
   in `test/perf/native/dune` and `test/perf/node/dune`.
2. Create a `Codemirror_perf.Bench.Case` per size. Construct the editor state,
   seeded document and operation script in `prepare ~iterations`. Refresh
   state in a local mutable wrapper when the real API returns immutable values.
   Use at least three sizes for a scaling workload, starting with, for example,
   32,768, 262,144 and 2,097,152 UTF-16 units. Choose stable `name` and
   `size_unit` identifiers.
3. Implement `run state ~iterations` using the real feature API. Keep the
   logical operation count independent of the number of internal nodes visited.
   In `observe state`, return the checksum, a list of unique named integer
   counters (or `[]`), and `None` or the result of
   `Codemirror_perf.Sharing.measure`. Pass the actual roots and a traversal of
   actual allocated nodes for a sharing probe.
4. Append `Editing.cases` (or the corresponding module's list) to `all` in
   `test/perf/cases/codemirror_perf_cases.ml`. Run `dune build @all`,
   `dune runtest`, `dune build @melange-tests`, and `dune build @perf-check`
   through the opam switch. Run both release commands above with the new
   `--case` name and compare reports with same-backend baselines.

## JSON Lines schema, version 1

| Field | Type and meaning |
| --- | --- |
| `schema_version` | Integer, currently `1` |
| `backend` | `native` or `melange-node` |
| `case`, `size_unit` | Stable ASCII identifiers. Legal characters are letters, digits, slash, dot, underscore and dash |
| `size` | Nonnegative input size in `size_unit` |
| `iterations`, `warmup_iterations` | Operations per timed batch and per warmup batch |
| `samples` | Array of `{elapsed_seconds, allocated_bytes}`. Seconds are finite and nonnegative. Allocation is total managed-heap bytes per batch or `null` |
| `retention` | `{before_bytes, after_bytes, growth_bytes}` after full collections in a separate pass, or `null` when disabled or unavailable. Growth is signed `after_bytes - before_bytes` |
| `observation` | `{checksum, counters, sharing}` from the final timed state. Checksum is an integer, counters map unique identifiers to integers, and sharing is `null` or `{before_nodes, after_nodes, shared_nodes}` |

## Compare a candidate with a baseline

```sh
node tooling/perf/compare.cjs baseline-native.jsonl candidate-native.jsonl \
  --max-time-ratio 2.0 --max-allocation-ratio 1.5 --max-scaling-ratio 2.0
```

The comparator prints the median time per operation at each size and the
largest-to-smallest time ratio for each size series. Reports must match by
backend, case, size, size unit, batch configuration, checksum, and available
memory probes. Optional thresholds gate the following metrics:

| Option | Metric |
| --- | --- |
| `--max-time-ratio` | Candidate median time per operation divided by baseline median |
| `--max-allocation-ratio` | Candidate median allocated bytes per batch divided by baseline median |
| `--max-extra-retained-bytes` | Candidate retained growth minus baseline retained growth |
| `--max-scaling-ratio` | Candidate largest-to-smallest time ratio divided by baseline ratio |
| `--min-shared-fraction` | Candidate shared nodes divided by its resulting node count |

Each threshold applies wherever its metric is available. Use `--case` to
produce narrower reports for workload-specific thresholds. Exit status is
`0` for a successful comparison, `1` for a crossed threshold, and `2` for
invalid or incompatible reports or a completely unavailable requested metric.
