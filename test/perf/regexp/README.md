# Regexp throughput and memory benchmark

Run `dune build @regexp-bench --force` with OCaml, Melange and Node installed.
The alias runs identical workloads on both backends. Cached scans count one
match per 1,024 UTF-16 code units. The 256-unit view workload creates a fresh
view for each search, so it measures preparation as well as matching. Inputs
are built outside the timed region.

Sample from macOS arm64 with the pinned toolchain: OCaml 5.5.2, Dune 3.24.2,
Melange 7.0.1-55 and Node 24.21.0. Throughput is in mebi code units per second and varies by host.

| Backend and workload | 1 Mi code units | 4 Mi code units | Memory per operation, 1 Mi / 4 Mi input |
| --- | ---: | ---: | --- |
| Native cached scan | 170 | 176 | 491,611 / 1,966,171 B allocated on the OCaml heap |
| Native fresh 256-unit view | 649 | 558 | 584 / 584 B allocated on the OCaml heap |
| Melange cached scan | 3,009 | 4,344 | 1,393,725 / 5,543,818 B sampled allocations on the V8 heap |
| Melange fresh 256-unit view | 193 | 204 | 11,760 / 11,762 B sampled allocations on the V8 heap |

Heap allocation measurement runs separately from the timed region. Preparing
a 256-unit native view also allocates a 512-byte Bigarray data buffer outside
the OCaml heap. V8 allocation values are estimates from the Node inspector's
4 KiB sampling interval and include samples of objects collected during the
run.
