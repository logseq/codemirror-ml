# Merge chunk integration with State

The behavioral reference is `@codemirror/merge` 6.13.0 at
[`d206cc871bf9f8bdaaa46e1030265da8bce468b5`](https://code.haverbeke.berlin/codemirror/merge/commit/d206cc871bf9f8bdaaa46e1030265da8bce468b5).
This slice covers the chunk computation API in `src/chunk.ts`. Split and
unified merge views, editor extensions, and DOM behavior are outside this slice.

## Public contract

- `Chunk.build` accepts two State text ropes and returns chunks in document
  order. `Chunk.update_a` and `Chunk.update_b` take the original chunks, the
  two resulting documents, and the edited side's State change description.
- Preserve CodeMirror's UTF-16 offsets, synthetic end positions, precise
  flag, line grouping, and handling of adjacent changed ranges. Empty edits
  return the existing chunk list. Unshifted, unaffected chunks retain
  physical identity. Shifted chunks retain their relative change lists.
- Use the pinned midpoint search when mapping update windows across chunks.
  Separate re-diff windows can produce overlapping chunks on a long line,
  and the chosen chunk affects the next window's bounds.
- Retain the generic `Chunk.Make` adapter and its existing descriptor
  interface.

## Representation and locality

Use the shared lossless UTF-16 type so the diff can read State text slices
directly. Keep the Merge UTF-16 constructor and slice API as compatibility
functions over that representation. The adapter reads only the document
ranges selected by the chunk algorithm, using State's rope slicing and
structural LF separators. Read line boundaries through the State rope
without materializing the containing line. Neither construction nor updates
encode the text as UTF-8. Rope and UTF-16 reuse follow State's persistent
representation.

## Verification

Run all twelve pinned chunk fixtures through the State-backed API and retain
the nineteen pinned diff fixtures. Add targeted incremental checks for
surrogate pairs, lone surrogates, both edited sides, unaffected chunks, and
overlapping incremental chunks. Retain the deterministic generic slice-volume
benchmark and check production update results and reuse on large State ropes.
Verify that a local update of a fragmented long line does not allocate
storage proportional to the full line on native OCaml. Run the native and
Melange test suites and both merge performance targets before pushing.

The existing per-call diff precision policy also applies to State chunks.
Upstream custom diff overrides can inherit an imprecise flag from a prior
unrelated call. This port reports a fresh precision flag for each operation.
